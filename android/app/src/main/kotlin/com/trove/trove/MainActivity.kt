package com.trove.trove

import android.Manifest
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.pdf.PdfRenderer
import android.net.Uri
import android.os.ParcelFileDescriptor
import android.provider.OpenableColumns
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import kotlin.math.hypot
import kotlin.math.min

/**
 * Native side of TROVE.
 *
 * Only the operations Android itself must perform live here:
 *  - ACTION_VIEW / ACTION_SEND over a FileProvider content URI (intents),
 *  - an ACTION_OPEN_DOCUMENT picker for imports (Storage Access Framework),
 *  - a package-visibility query so the UI can say whether a PDF reader exists.
 *
 * Everything else — storage, database, PDF building — stays in Dart.
 */
class MainActivity : FlutterActivity() {

    companion object {
        private const val CHANNEL = "com.trove.trove/intents"
        private const val PICK_REQUEST = 4821
        private const val CAMERA_REQUEST = 4822
        private const val PDF_MIME = "application/pdf"
    }

    private var pendingPick: MethodChannel.Result? = null
    private var pendingPermission: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openFile" -> dispatchIntent(Intent.ACTION_VIEW, call, result)
                    "shareFile" -> dispatchIntent(Intent.ACTION_SEND, call, result)
                    "canOpenPdf" -> result.success(canOpenPdf())
                    "pickDocument" -> pickDocument(result)
                    "cameraPermissionStatus" -> result.success(cameraPermissionState())
                    "requestCameraPermission" -> requestCameraPermission(result)
                    "openAppSettings" -> result.success(openAppSettings())
                    "imageRectify" -> result.success(
                        imageRectify(
                            call.argument<String>("sourcePath"),
                            call.argument<String>("outputPath"),
                            call.argument<List<Double>>("corners"),
                            call.argument<Int>("maxWidth") ?: 1700
                        )
                    )
                    "imageThumbnail" -> result.success(
                        imageThumbnail(
                            call.argument<String>("sourcePath"),
                            call.argument<String>("outputPath"),
                            call.argument<Int>("width") ?: 480
                        )
                    )
                    "pdfPageCount" -> result.success(
                        pdfPageCount(call.argument<String>("path"))
                    )
                    "pdfRenderPage" -> result.success(
                        pdfRenderPage(
                            call.argument<String>("path"),
                            call.argument<Int>("index") ?: 0,
                            call.argument<Int>("width") ?: 900
                        )
                    )
                    "appStoragePaths" -> result.success(
                        mapOf(
                            "files" to filesDir.absolutePath,
                            "cache" to cacheDir.absolutePath
                        )
                    )
                    else -> result.notImplemented()
                }
            }
    }

    /** Resolves the file to a content URI and lets Android route the intent. */
    private fun dispatchIntent(action: String, call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path")
        val mime = call.argument<String>("mimeType") ?: PDF_MIME

        if (path.isNullOrBlank()) {
            result.success("The file path is missing.")
            return
        }

        val file = File(path)
        if (!file.exists()) {
            result.success("That file is no longer in local storage.")
            return
        }

        try {
            val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
            val intent = if (action == Intent.ACTION_SEND) {
                Intent(Intent.ACTION_SEND).apply {
                    type = mime
                    putExtra(Intent.EXTRA_STREAM, uri)
                    // The receiving app gets read access to this one URI only.
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
            } else {
                Intent(Intent.ACTION_VIEW).apply {
                    setDataAndType(uri, mime)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
            }

            val launcher = if (action == Intent.ACTION_SEND) {
                Intent.createChooser(intent, "Share document")
            } else {
                intent
            }
            startActivity(launcher)
            result.success("ok")
        } catch (error: ActivityNotFoundException) {
            result.success("No installed app can open that file.")
        } catch (error: Exception) {
            result.success(error.localizedMessage ?: "Android could not open that file.")
        }
    }

    // ----------------------------------------------------------------
    // Runtime permission: CAMERA
    // ----------------------------------------------------------------

    private fun isCameraGranted(): Boolean =
        ContextCompat.checkSelfPermission(this, Manifest.permission.CAMERA) ==
            PackageManager.PERMISSION_GRANTED

    /**
     * Current state without prompting.
     *
     * `shouldShowRequestPermissionRationale` is false both before the first ask
     * and after a permanent denial, so the two are separated by remembering
     * whether this app has already shown the dialog at least once.
     */
    private fun cameraPermissionState(): String {
        if (isCameraGranted()) return "granted"
        val askedBefore = getPreferences(MODE_PRIVATE)
            .getBoolean("camera_requested", false)
        val canAskAgain = ActivityCompat.shouldShowRequestPermissionRationale(
            this,
            Manifest.permission.CAMERA
        )
        return if (askedBefore && !canAskAgain) "permanentlyDenied" else "denied"
    }

    private fun requestCameraPermission(result: MethodChannel.Result) {
        if (isCameraGranted()) {
            result.success("granted")
            return
        }
        if (pendingPermission != null) {
            result.success(cameraPermissionState())
            return
        }
        pendingPermission = result
        getPreferences(MODE_PRIVATE).edit()
            .putBoolean("camera_requested", true)
            .apply()
        ActivityCompat.requestPermissions(
            this,
            arrayOf(Manifest.permission.CAMERA),
            CAMERA_REQUEST
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        if (requestCode == CAMERA_REQUEST) {
            pendingPermission?.success(cameraPermissionState())
            pendingPermission = null
            return
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    private fun openAppSettings(): Boolean {
        return try {
            startActivity(
                Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.fromParts("package", packageName, null)
                )
            )
            true
        } catch (error: Exception) {
            false
        }
    }

    // ----------------------------------------------------------------
    // Bitmap work: perspective correction and thumbnails
    // ----------------------------------------------------------------

    /**
     * Warps the quadrilateral given by [corners] (normalised 0..1, order
     * top-left, top-right, bottom-right, bottom-left) into a rectangle and
     * writes the result as JPEG.
     *
     * `Matrix.setPolyToPoly` computes the projective transform from the four
     * source corners to the four corners of the output bitmap; drawing the
     * decoded bitmap through that matrix is a single GPU-backed blit.
     */
    private fun imageRectify(
        sourcePath: String?,
        outputPath: String?,
        corners: List<Double>?,
        maxWidth: Int
    ): String? {
        if (sourcePath.isNullOrBlank() || outputPath.isNullOrBlank()) return null
        if (corners == null || corners.size != 8) return null
        val source = BitmapFactory.decodeFile(sourcePath) ?: return null
        var output: Bitmap? = null
        return try {
            val width = source.width.toFloat()
            val height = source.height.toFloat()
            val quad = floatArrayOf(
                (corners[0] * width).toFloat(), (corners[1] * height).toFloat(),
                (corners[2] * width).toFloat(), (corners[3] * height).toFloat(),
                (corners[4] * width).toFloat(), (corners[5] * height).toFloat(),
                (corners[6] * width).toFloat(), (corners[7] * height).toFloat()
            )

            fun length(x1: Float, y1: Float, x2: Float, y2: Float): Float =
                hypot((x2 - x1).toDouble(), (y2 - y1).toDouble()).toFloat()

            // Output size is the mean of the opposing edges of the quad.
            val outWidth = (length(quad[0], quad[1], quad[2], quad[3]) +
                length(quad[6], quad[7], quad[4], quad[5])) / 2f
            val outHeight = (length(quad[0], quad[1], quad[6], quad[7]) +
                length(quad[2], quad[3], quad[4], quad[5])) / 2f
            if (outWidth < 8f || outHeight < 8f) return null

            val scale = min(1f, maxWidth.toFloat() / outWidth)
            val targetWidth = (outWidth * scale).toInt().coerceAtLeast(16)
            val targetHeight = (outHeight * scale).toInt().coerceAtLeast(16)

            val destination = floatArrayOf(
                0f, 0f,
                targetWidth.toFloat() - 1f, 0f,
                targetWidth.toFloat() - 1f, targetHeight.toFloat() - 1f,
                0f, targetHeight.toFloat() - 1f
            )

            val matrix = Matrix()
            if (!matrix.setPolyToPoly(quad, 0, destination, 0, 4)) return null

            val bitmap = Bitmap.createBitmap(
                targetWidth,
                targetHeight,
                Bitmap.Config.ARGB_8888
            )
            output = bitmap
            bitmap.eraseColor(Color.WHITE)
            Canvas(bitmap).drawBitmap(
                source,
                matrix,
                Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG)
            )
            writeJpeg(bitmap, outputPath, 88)
        } catch (error: Exception) {
            null
        } finally {
            output?.recycle()
            source.recycle()
        }
    }

    /** Writes a width-limited JPEG copy of [sourcePath] to [outputPath]. */
    private fun imageThumbnail(
        sourcePath: String?,
        outputPath: String?,
        width: Int
    ): String? {
        if (sourcePath.isNullOrBlank() || outputPath.isNullOrBlank()) return null
        val source = BitmapFactory.decodeFile(sourcePath) ?: return null
        var scaled: Bitmap? = null
        return try {
            val targetWidth = width.coerceIn(80, 1024)
            if (source.width <= targetWidth) {
                writeJpeg(source, outputPath, 82)
            } else {
                val ratio = targetWidth.toFloat() / source.width
                val targetHeight = (source.height * ratio).toInt().coerceAtLeast(1)
                val bitmap = Bitmap.createScaledBitmap(
                    source,
                    targetWidth,
                    targetHeight,
                    true
                )
                scaled = bitmap
                writeJpeg(bitmap, outputPath, 82)
            }
        } catch (error: Exception) {
            null
        } finally {
            scaled?.recycle()
            source.recycle()
        }
    }

    private fun writeJpeg(bitmap: Bitmap, outputPath: String, quality: Int): String? {
        val target = File(outputPath)
        target.parentFile?.mkdirs()
        FileOutputStream(target).use { stream ->
            if (!bitmap.compress(Bitmap.CompressFormat.JPEG, quality, stream)) {
                return null
            }
        }
        return target.absolutePath
    }

    // ----------------------------------------------------------------
    // In-app PDF rendering: android.graphics.pdf.PdfRenderer
    // ----------------------------------------------------------------

    private fun openPdfRenderer(path: String?): Pair<ParcelFileDescriptor, PdfRenderer>? {
        if (path.isNullOrBlank()) return null
        val file = File(path)
        if (!file.exists()) return null
        return try {
            val descriptor = ParcelFileDescriptor.open(
                file,
                ParcelFileDescriptor.MODE_READ_ONLY
            )
            descriptor to PdfRenderer(descriptor)
        } catch (error: Exception) {
            null
        }
    }

    private fun pdfPageCount(path: String?): Int? {
        val opened = openPdfRenderer(path) ?: return null
        val (descriptor, renderer) = opened
        return try {
            renderer.pageCount
        } catch (error: Exception) {
            null
        } finally {
            renderer.close()
            descriptor.close()
        }
    }

    /**
     * Renders one page to a PNG in the cache directory and returns its path.
     * Rendering to the cache keeps the page bitmap out of the Dart heap.
     */
    private fun pdfRenderPage(path: String?, index: Int, width: Int): String? {
        val opened = openPdfRenderer(path) ?: return null
        val (descriptor, renderer) = opened
        return try {
            if (index < 0 || index >= renderer.pageCount) return null
            renderer.openPage(index).use { page ->
                val targetWidth = width.coerceIn(240, 1600)
                val scale = targetWidth.toFloat() / page.width
                val targetHeight = (page.height * scale).toInt().coerceAtLeast(1)
                val bitmap = Bitmap.createBitmap(
                    targetWidth,
                    targetHeight,
                    Bitmap.Config.ARGB_8888
                )
                // PdfRenderer leaves unpainted pixels transparent; a white
                // sheet matches how the document looks on paper.
                bitmap.eraseColor(Color.WHITE)
                page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)

                val directory = File(cacheDir, "trove_pdf_preview")
                if (!directory.exists()) directory.mkdirs()
                val safeName = File(path).name.hashCode().toUInt().toString(16)
                val target = File(directory, "${safeName}_${index}_$targetWidth.png")
                FileOutputStream(target).use { output ->
                    bitmap.compress(Bitmap.CompressFormat.PNG, 100, output)
                }
                bitmap.recycle()
                target.absolutePath
            }
        } catch (error: Exception) {
            null
        } finally {
            renderer.close()
            descriptor.close()
        }
    }

    /** Package-visibility safe check for an installed PDF viewer. */
    private fun canOpenPdf(): Boolean {
        val intent = Intent(Intent.ACTION_VIEW).apply { type = PDF_MIME }
        return packageManager.queryIntentActivities(intent, 0).isNotEmpty()
    }

    /**
     * Opens the system document picker. The chosen content is copied into the
     * app cache first, so Dart receives a normal file path instead of a
     * content:// URI that only the resolver can read.
     */
    private fun pickDocument(result: MethodChannel.Result) {
        if (pendingPick != null) {
            result.success(null)
            return
        }
        pendingPick = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            putExtra(
                Intent.EXTRA_MIME_TYPES,
                arrayOf(PDF_MIME, "image/jpeg", "image/png", "image/webp")
            )
        }
        try {
            startActivityForResult(intent, PICK_REQUEST)
        } catch (error: ActivityNotFoundException) {
            pendingPick = null
            result.success(null)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != PICK_REQUEST) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = pendingPick
        pendingPick = null

        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result?.success(null)
            return
        }

        try {
            var displayName = "Imported document"
            contentResolver.query(
                uri,
                arrayOf(OpenableColumns.DISPLAY_NAME),
                null,
                null,
                null
            )?.use { cursor ->
                if (cursor.moveToFirst() && !cursor.isNull(0)) {
                    displayName = cursor.getString(0) ?: displayName
                }
            }

            val mime = contentResolver.getType(uri) ?: PDF_MIME
            val directory = File(cacheDir, "trove_import").apply { mkdirs() }
            val safeName = displayName.replace(Regex("[^A-Za-z0-9._-]"), "_")
                .ifBlank { "import_${System.currentTimeMillis()}" }
            val target = File(directory, safeName)

            contentResolver.openInputStream(uri)?.use { input ->
                target.outputStream().use { output -> input.copyTo(output) }
            } ?: throw IllegalStateException("The picked file could not be read")

            result?.success(
                mapOf(
                    "path" to target.absolutePath,
                    "name" to displayName,
                    "mimeType" to mime
                )
            )
        } catch (error: Exception) {
            result?.success(null)
        }
    }
}
