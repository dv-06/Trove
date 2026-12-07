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
import android.media.ExifInterface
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
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.acos
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt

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

        // Filter identifiers shared with lib/core/scan_filters.dart.
        private const val FILTER_ORIGINAL = "original"
        private const val FILTER_GRAYSCALE = "grayscale"
        private const val FILTER_BLACK_WHITE = "blackWhite"
        private const val FILTER_ENHANCED = "enhanced"
        private const val STRIP_ROWS = 64
    }

    private var pendingPick: MethodChannel.Result? = null
    private var pendingPermission: MethodChannel.Result? = null
    // Single-threaded worker keeps heavy bitmap/PDF work off the UI thread and
    // prevents concurrent large allocations on low-memory devices.
    private val workerExecutor: ExecutorService = Executors.newSingleThreadExecutor()

    override fun onDestroy() {
        workerExecutor.shutdown()
        super.onDestroy()
    }

    private fun runOffUiThread(result: MethodChannel.Result, work: () -> Any?) {
        workerExecutor.execute {
            val value = try {
                work()
            } catch (_: Throwable) {
                null
            }
            runOnUiThread {
                if (!isDestroyed) {
                    try {
                        result.success(value)
                    } catch (_: Exception) {
                    }
                }
            }
        }
    }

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
                    "imageRectify" -> {
                        val sourcePath = call.argument<String>("sourcePath")
                        val outputPath = call.argument<String>("outputPath")
                        val corners = call.argument<List<Double>>("corners")
                        val maxWidth = call.argument<Int>("maxWidth") ?: 1700
                        val filter = call.argument<String>("filter") ?: FILTER_ORIGINAL
                        runOffUiThread(result) {
                            imageRectify(sourcePath, outputPath, corners, maxWidth, filter)
                        }
                    }
                    "imageDetectDocument" -> {
                        val sourcePath = call.argument<String>("sourcePath")
                        runOffUiThread(result) {
                            imageDetectDocument(sourcePath)
                        }
                    }
                    "imageFilterPreview" -> {
                        val sourcePath = call.argument<String>("sourcePath")
                        val outputPath = call.argument<String>("outputPath")
                        val filter = call.argument<String>("filter") ?: FILTER_ORIGINAL
                        val width = call.argument<Int>("width") ?: 900
                        runOffUiThread(result) {
                            imageFilterPreview(sourcePath, outputPath, filter, width)
                        }
                    }
                    "imageThumbnail" -> {
                        val sourcePath = call.argument<String>("sourcePath")
                        val outputPath = call.argument<String>("outputPath")
                        val width = call.argument<Int>("width") ?: 480
                        runOffUiThread(result) {
                            imageThumbnail(sourcePath, outputPath, width)
                        }
                    }
                    "pdfPageCount" -> {
                        val path = call.argument<String>("path")
                        runOffUiThread(result) {
                            pdfPageCount(path)
                        }
                    }
                    "pdfRenderPage" -> {
                        val path = call.argument<String>("path")
                        val index = call.argument<Int>("index") ?: 0
                        val width = call.argument<Int>("width") ?: 900
                        runOffUiThread(result) {
                            pdfRenderPage(path, index, width)
                        }
                    }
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

    private fun readExifOrientation(sourcePath: String): Int {
        return try {
            ExifInterface(sourcePath).getAttributeInt(
                ExifInterface.TAG_ORIENTATION,
                ExifInterface.ORIENTATION_NORMAL
            )
        } catch (_: Exception) {
            ExifInterface.ORIENTATION_NORMAL
        }
    }

    private fun isOrientationSwappingAxes(orientation: Int): Boolean =
        orientation == ExifInterface.ORIENTATION_ROTATE_90 ||
            orientation == ExifInterface.ORIENTATION_ROTATE_270 ||
            orientation == ExifInterface.ORIENTATION_TRANSPOSE ||
            orientation == ExifInterface.ORIENTATION_TRANSVERSE

    private fun buildExifMatrix(
        rawWidth: Float,
        rawHeight: Float,
        orientation: Int
    ): Matrix {
        val matrix = Matrix()
        when (orientation) {
            ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> {
                matrix.setScale(-1f, 1f)
                matrix.postTranslate(rawWidth, 0f)
            }
            ExifInterface.ORIENTATION_ROTATE_180 -> {
                matrix.setRotate(180f)
                matrix.postTranslate(rawWidth, rawHeight)
            }
            ExifInterface.ORIENTATION_FLIP_VERTICAL -> {
                matrix.setScale(1f, -1f)
                matrix.postTranslate(0f, rawHeight)
            }
            ExifInterface.ORIENTATION_TRANSPOSE -> {
                matrix.setRotate(90f)
                matrix.postScale(-1f, 1f)
            }
            ExifInterface.ORIENTATION_ROTATE_90 -> {
                matrix.setRotate(90f)
                matrix.postTranslate(rawHeight, 0f)
            }
            ExifInterface.ORIENTATION_TRANSVERSE -> {
                matrix.setRotate(270f)
                matrix.postScale(-1f, 1f)
                matrix.postTranslate(rawHeight, rawWidth)
            }
            ExifInterface.ORIENTATION_ROTATE_270 -> {
                matrix.setRotate(270f)
                matrix.postTranslate(0f, rawWidth)
            }
        }
        return matrix
    }

    /**
     * Warps the quadrilateral given by [corners] (normalised 0..1 in upright
     * EXIF-oriented coordinates, order TL, TR, BR, BL) into a rectangle and
     * writes the result as JPEG.
     *
     * Combines EXIF rotation and `Matrix.setPolyToPoly` into one blit so we
     * never allocate a second full-resolution bitmap, and recycles the source
     * before applying the pixel filter to keep peak RAM low on 2 GB devices.
     */
    private fun imageRectify(
        sourcePath: String?,
        outputPath: String?,
        corners: List<Double>?,
        maxWidth: Int,
        filter: String
    ): String? {
        if (sourcePath.isNullOrBlank() || outputPath.isNullOrBlank()) return null
        if (corners == null || corners.size != 8) return null
        for (value in corners) {
            if (!value.isFinite() || value < 0.0 || value > 1.0) return null
        }

        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(sourcePath, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null

        val orientation = readExifOrientation(sourcePath)
        val swapsAxes = isOrientationSwappingAxes(orientation)
        val fullOrientedW = (if (swapsAxes) bounds.outHeight else bounds.outWidth).toFloat()
        val fullOrientedH = (if (swapsAxes) bounds.outWidth else bounds.outHeight).toFloat()

        fun length(x1: Float, y1: Float, x2: Float, y2: Float): Float =
            hypot((x2 - x1).toDouble(), (y2 - y1).toDouble()).toFloat()

        val fullOutWidth = (length(
            (corners[0] * fullOrientedW).toFloat(),
            (corners[1] * fullOrientedH).toFloat(),
            (corners[2] * fullOrientedW).toFloat(),
            (corners[3] * fullOrientedH).toFloat()
        ) + length(
            (corners[6] * fullOrientedW).toFloat(),
            (corners[7] * fullOrientedH).toFloat(),
            (corners[4] * fullOrientedW).toFloat(),
            (corners[5] * fullOrientedH).toFloat()
        )) / 2f
        val fullOutHeight = (length(
            (corners[0] * fullOrientedW).toFloat(),
            (corners[1] * fullOrientedH).toFloat(),
            (corners[6] * fullOrientedW).toFloat(),
            (corners[7] * fullOrientedH).toFloat()
        ) + length(
            (corners[2] * fullOrientedW).toFloat(),
            (corners[3] * fullOrientedH).toFloat(),
            (corners[4] * fullOrientedW).toFloat(),
            (corners[5] * fullOrientedH).toFloat()
        )) / 2f
        if (fullOutWidth < 8f || fullOutHeight < 8f) return null

        val boundedMax = maxWidth.coerceIn(240, 2200)
        val scale = min(1f, boundedMax.toFloat() / fullOutWidth)
        val targetWidth = (fullOutWidth * scale).toInt().coerceAtLeast(16)
        val targetHeight = (fullOutHeight * scale).toInt().coerceAtLeast(16)

        // Subsample huge camera photos only when the cropped quad still keeps at
        // least targetWidth/targetHeight pixels, cutting heap usage up to 4x.
        var sampleSize = 1
        while (
            fullOutWidth / (sampleSize * 2) >= targetWidth &&
            fullOutHeight / (sampleSize * 2) >= targetHeight &&
            max(bounds.outWidth, bounds.outHeight) / (sampleSize * 2) >= boundedMax
        ) {
            sampleSize *= 2
        }

        val source = decodeWithRetry(sourcePath, sampleSize) ?: return null
        var output: Bitmap? = null
        return try {
            val decodedOrientedW =
                (if (swapsAxes) source.height else source.width).toFloat()
            val decodedOrientedH =
                (if (swapsAxes) source.width else source.height).toFloat()
            val quad = floatArrayOf(
                (corners[0] * decodedOrientedW).toFloat(),
                (corners[1] * decodedOrientedH).toFloat(),
                (corners[2] * decodedOrientedW).toFloat(),
                (corners[3] * decodedOrientedH).toFloat(),
                (corners[4] * decodedOrientedW).toFloat(),
                (corners[5] * decodedOrientedH).toFloat(),
                (corners[6] * decodedOrientedW).toFloat(),
                (corners[7] * decodedOrientedH).toFloat()
            )

            val destination = floatArrayOf(
                0f, 0f,
                targetWidth.toFloat() - 1f, 0f,
                targetWidth.toFloat() - 1f, targetHeight.toFloat() - 1f,
                0f, targetHeight.toFloat() - 1f
            )

            val polyMatrix = Matrix()
            if (!polyMatrix.setPolyToPoly(quad, 0, destination, 0, 4)) return null

            val exifMatrix = buildExifMatrix(
                source.width.toFloat(),
                source.height.toFloat(),
                orientation
            )
            val totalMatrix = Matrix(polyMatrix)
            totalMatrix.preConcat(exifMatrix)

            val bitmap = Bitmap.createBitmap(
                targetWidth,
                targetHeight,
                Bitmap.Config.ARGB_8888
            )
            output = bitmap
            bitmap.eraseColor(Color.WHITE)
            Canvas(bitmap).drawBitmap(
                source,
                totalMatrix,
                Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG)
            )
            // Release the decoded source before filtering so both bitmaps are
            // not held through pixel loops and JPEG compression.
            source.recycle()

            applyFilter(bitmap, filter)
            writeJpeg(bitmap, outputPath, 90)
        } catch (_: Throwable) {
            null
        } finally {
            output?.recycle()
            if (!source.isRecycled) source.recycle()
        }
    }

    private fun decodeWithRetry(sourcePath: String, initialSampleSize: Int): Bitmap? {
        var sampleSize = initialSampleSize.coerceAtLeast(1)
        for (attempt in 0..2) {
            val options = BitmapFactory.Options().apply {
                inSampleSize = sampleSize
                inPreferredConfig = Bitmap.Config.ARGB_8888
            }
            try {
                val decoded = BitmapFactory.decodeFile(sourcePath, options)
                if (decoded != null) return decoded
                return null
            } catch (_: OutOfMemoryError) {
                sampleSize *= 2
            }
        }
        return null
    }

    /** Writes a width-limited, EXIF-upright JPEG copy of [sourcePath] to [outputPath]. */
    private fun imageThumbnail(
        sourcePath: String?,
        outputPath: String?,
        width: Int
    ): String? {
        if (sourcePath.isNullOrBlank() || outputPath.isNullOrBlank()) return null
        val targetWidth = width.coerceIn(80, 1024)
        val source = decodeSized(sourcePath, targetWidth, mutable = false) ?: return null
        var scaled: Bitmap? = null
        return try {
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
        } catch (_: Throwable) {
            null
        } finally {
            scaled?.recycle()
            source.recycle()
        }
    }

    // ----------------------------------------------------------------
    // Document edge detection
    // ----------------------------------------------------------------

    private data class Point2D(val x: Float, val y: Float)

    private data class HoughLine(val rho: Float, val thetaRad: Float, val votes: Int)

    /**
     * Finds the page in the captured frame and returns its four corners as
     * normalised TL, TR, BR, BL pairs, or null when no plausible page exists.
     *
     * Detection runs on an EXIF-oriented, downscaled copy (<= 512 px) so a
     * 13 MP photo never pressures low-end RAM. We combine:
     *  1. Morphologically-closed Otsu flood-fill + convex-hull 4-corner
     *     simplification (handles text, dark borders, rotated & perspective
     *     quads, and both light-on-dark and dark-on-light scenes).
     *  2. Gradient-guided Hough line intersection (handles uneven lighting and
     *     shadows that split a single global threshold, plus near-full-frame pages).
     * Candidates are scored on geometry and Sobel edge alignment and returned
     * in canonical TL, TR, BR, BL order, or null if no clear document exists.
     */
    private fun imageDetectDocument(sourcePath: String?): List<Double>? {
        if (sourcePath.isNullOrBlank()) return null
        val bitmap = decodeSized(sourcePath, 512, mutable = false) ?: return null
        return try {
            val width = bitmap.width
            val height = bitmap.height
            if (width < 32 || height < 32) return null

            val count = width * height
            val pixels = IntArray(count)
            bitmap.getPixels(pixels, 0, width, 0, 0, width, height)

            val luminance = IntArray(count)
            for (index in 0 until count) {
                val color = pixels[index]
                val red = (color ushr 16) and 0xFF
                val green = (color ushr 8) and 0xFF
                val blue = color and 0xFF
                luminance[index] = (red * 299 + green * 587 + blue * 114) / 1000
            }

            // Morphological closing fills dark text lines and thin dark
            // borders inside light paper; opening cleans bright speckles on
            // dark documents.
            val closed = morphClose(luminance, width, height, radius = 2)
            val smoothed = boxBlur3x3(closed, width, height)
            val gradMag = sobelMagnitude(smoothed, width, height)

            val closedHist = IntArray(256)
            for (value in closed) closedHist[value]++
            val closedOtsu = otsuThreshold(closedHist, count)

            val centreMean = meanLuminance(
                closed,
                width,
                width / 4,
                height / 4,
                width * 3 / 4,
                height * 3 / 4
            )
            val borderMean = borderLuminance(closed, width, height)
            val documentIsBright = centreMean >= borderMean

            val candidates = ArrayList<FloatArray>(8)

            // 1. Region candidates on morphologically closed/opened luminance.
            detectRegionQuad(closed, width, height, closedOtsu, true, erodeMask = false)
                ?.let { candidates.add(it) }
            detectRegionQuad(closed, width, height, closedOtsu, true, erodeMask = true)
                ?.let { candidates.add(it) }

            val opened = morphOpen(luminance, width, height, radius = 2)
            val openedHist = IntArray(256)
            for (value in opened) openedHist[value]++
            val openedOtsu = otsuThreshold(openedHist, count)
            detectRegionQuad(opened, width, height, openedOtsu, false, erodeMask = false)
                ?.let { candidates.add(it) }
            detectRegionQuad(opened, width, height, openedOtsu, false, erodeMask = true)
                ?.let { candidates.add(it) }

            // 2. Gradient-guided Hough line candidates (resilient to shadows).
            candidates.addAll(detectHoughQuads(smoothed, gradMag, width, height))

            var bestQuad: FloatArray? = null
            var bestScore = -1.0
            for (rawQuad in candidates) {
                val ordered = canonicalizeQuad(rawQuad) ?: continue
                val score = scoreQuad(
                    ordered,
                    smoothed,
                    gradMag,
                    width,
                    height,
                    preferBright = documentIsBright
                )
                if (score > bestScore) {
                    bestScore = score
                    bestQuad = ordered
                }
            }

            if (bestQuad == null || bestScore < 12.0) return null

            List(8) { index ->
                val value = bestQuad[index] / if (index % 2 == 0) width else height
                value.coerceIn(0f, 1f).toDouble()
            }
        } catch (_: Throwable) {
            null
        } finally {
            bitmap.recycle()
        }
    }

    /**
     * Flood fills the binary mask connected to the centre and reduces its
     * convex hull to four vertices so rotated and perspective-skewed pages keep
     * accurate corners without being thrown off by stray boundary bumps.
     */
    private fun detectRegionQuad(
        luminance: IntArray,
        width: Int,
        height: Int,
        threshold: Int,
        documentIsBright: Boolean,
        erodeMask: Boolean
    ): FloatArray? {
        val count = width * height
        var mask = ByteArray(count)
        for (index in 0 until count) {
            val bright = luminance[index] > threshold
            mask[index] = if (bright == documentIsBright) 1 else 0
        }
        if (erodeMask) {
            mask = erodeBinary(mask, width, height)
        }

        // Seed at the mask pixel closest to the frame centre.
        val centreX = width / 2
        val centreY = height / 2
        var seedX = -1
        var seedY = -1
        var bestDistance = Long.MAX_VALUE
        for (y in 0 until height) {
            val row = y * width
            for (x in 0 until width) {
                if (mask[row + x].toInt() == 0) continue
                val dx = (x - centreX).toLong()
                val dy = (y - centreY).toLong()
                val distance = dx * dx + dy * dy
                if (distance < bestDistance) {
                    bestDistance = distance
                    seedX = x
                    seedY = y
                }
            }
        }
        if (seedX < 0) return null

        val visited = ByteArray(count)
        val queue = IntArray(count)
        var head = 0
        var tail = 0
        val seedIndex = seedY * width + seedX
        queue[tail++] = seedIndex
        visited[seedIndex] = 1

        val boundary = ArrayList<Point2D>(2048)
        while (head < tail) {
            val index = queue[head++]
            val y = index / width
            val x = index - y * width

            var isBoundary = x == 0 || x == width - 1 || y == 0 || y == height - 1
            if (x > 0) {
                val next = index - 1
                if (mask[next].toInt() == 1) {
                    if (visited[next].toInt() == 0) {
                        visited[next] = 1
                        queue[tail++] = next
                    }
                } else {
                    isBoundary = true
                }
            }
            if (x + 1 < width) {
                val next = index + 1
                if (mask[next].toInt() == 1) {
                    if (visited[next].toInt() == 0) {
                        visited[next] = 1
                        queue[tail++] = next
                    }
                } else {
                    isBoundary = true
                }
            }
            if (y > 0) {
                val next = index - width
                if (mask[next].toInt() == 1) {
                    if (visited[next].toInt() == 0) {
                        visited[next] = 1
                        queue[tail++] = next
                    }
                } else {
                    isBoundary = true
                }
            }
            if (y + 1 < height) {
                val next = index + width
                if (mask[next].toInt() == 1) {
                    if (visited[next].toInt() == 0) {
                        visited[next] = 1
                        queue[tail++] = next
                    }
                } else {
                    isBoundary = true
                }
            }

            if (isBoundary) {
                val pad = if (erodeMask) 1f else 0f
                boundary.add(
                    Point2D(
                        x.toFloat().coerceIn(pad, width - 1f - pad),
                        y.toFloat().coerceIn(pad, height - 1f - pad)
                    )
                )
            }
        }

        val area = tail
        if (area < count * 0.04 || boundary.size < 4) return null

        val hull = convexHull(boundary)
        if (hull.size < 4) return null

        val simplified = simplifyPolygonToQuad(hull) ?: return null
        return floatArrayOf(
            simplified[0].x, simplified[0].y,
            simplified[1].x, simplified[1].y,
            simplified[2].x, simplified[2].y,
            simplified[3].x, simplified[3].y
        )
    }

    /**
     * Gradient-aligned Hough line detector that pairs two near-perpendicular
     * families of dominant edges around the frame to form candidate quads.
     */
    private fun detectHoughQuads(
        smoothed: IntArray,
        gradMag: IntArray,
        width: Int,
        height: Int
    ): List<FloatArray> {
        val result = ArrayList<FloatArray>()
        val hist = IntArray(256)
        var edgeCount = 0
        for (y in 2 until height - 2) {
            val row = y * width
            for (x in 2 until width - 2) {
                val m = (gradMag[row + x] / 4).coerceIn(0, 255)
                hist[m]++
                edgeCount++
            }
        }
        if (edgeCount == 0) return result

        // Keep top ~10% strongest gradient pixels above noise floor.
        var threshold = 24
        var acc = 0
        val target = (edgeCount * 0.10).toInt()
        for (v in 255 downTo 0) {
            acc += hist[v]
            if (acc >= target) {
                threshold = max(24, v * 4)
                break
            }
        }

        val thetaCount = 90 // 2-degree steps over 0..178
        val maxRho = hypot(width.toDouble(), height.toDouble()).toInt() + 2
        val rhoStep = 2
        val rhoBins = (2 * maxRho) / rhoStep + 1
        val accum = IntArray(thetaCount * rhoBins)

        val cosTable = FloatArray(thetaCount)
        val sinTable = FloatArray(thetaCount)
        for (t in 0 until thetaCount) {
            val rad = t * 2.0 * PI / 180.0
            cosTable[t] = cos(rad).toFloat()
            sinTable[t] = sin(rad).toFloat()
        }

        for (y in 2 until height - 2) {
            val row = y * width
            for (x in 2 until width - 2) {
                val mag = gradMag[row + x]
                if (mag < threshold) continue

                val gx = -smoothed[row - width + x - 1] + smoothed[row - width + x + 1] -
                    2 * smoothed[row + x - 1] + 2 * smoothed[row + x + 1] -
                    smoothed[row + width + x - 1] + smoothed[row + width + x + 1]
                val gy = -smoothed[row - width + x - 1] - 2 * smoothed[row - width + x] -
                    smoothed[row - width + x + 1] + smoothed[row + width + x - 1] +
                    2 * smoothed[row + width + x] + smoothed[row + width + x + 1]

                var deg = (atan2(gy.toDouble(), gx.toDouble()) * 180.0 / PI) % 180.0
                if (deg < 0) deg += 180.0
                val centerBin = (deg / 2.0).roundToInt() % thetaCount

                for (offset in -3..3) {
                    val t = (centerBin + offset + thetaCount) % thetaCount
                    val rho = x * cosTable[t] + y * sinTable[t]
                    val rBin = ((rho + maxRho) / rhoStep).roundToInt().coerceIn(0, rhoBins - 1)
                    accum[t * rhoBins + rBin]++
                }
            }
        }

        // Non-maxima peak extraction.
        val minVotes = max(16, min(width, height) / 10)
        val rawPeaks = ArrayList<HoughLine>()
        for (t in 0 until thetaCount) {
            val base = t * rhoBins
            for (r in 1 until rhoBins - 1) {
                val votes = accum[base + r]
                if (votes < minVotes) continue
                if (votes >= accum[base + r - 1] && votes >= accum[base + r + 1]) {
                    val rho = r * rhoStep - maxRho
                    rawPeaks.add(HoughLine(rho.toFloat(), (t * 2.0 * PI / 180.0).toFloat(), votes))
                }
            }
        }
        rawPeaks.sortByDescending { it.votes }

        val lines = ArrayList<HoughLine>(10)
        val minRhoGap = 0.09f * min(width, height)
        for (peak in rawPeaks) {
            var tooClose = false
            for (kept in lines) {
                var dTheta = abs(peak.thetaRad - kept.thetaRad)
                if (dTheta > PI / 2) dTheta = (PI - dTheta).toFloat()
                if (dTheta < 0.22f) { // < ~12.5 deg
                    val sameSign = abs(peak.thetaRad - kept.thetaRad) < PI / 2
                    val drho = if (sameSign) abs(peak.rho - kept.rho) else abs(peak.rho + kept.rho)
                    if (drho < minRhoGap) {
                        tooClose = true
                        break
                    }
                }
            }
            if (!tooClose) {
                lines.add(peak)
                if (lines.size >= 10) break
            }
        }
        if (lines.size < 4) return result

        // Pair nearly-parallel lines and intersect perpendicular pairs.
        val parallelPairs = ArrayList<Pair<HoughLine, HoughLine>>()
        val minPairSeparation = 0.20f * min(width, height)
        for (i in 0 until lines.size) {
            for (j in i + 1 until lines.size) {
                val a = lines[i]
                val b = lines[j]
                var dTheta = abs(a.thetaRad - b.thetaRad)
                if (dTheta > PI / 2) dTheta = (PI - dTheta).toFloat()
                if (dTheta > 0.35f) continue // > 20 deg apart -> not opposite sides
                val sameDir = abs(a.thetaRad - b.thetaRad) < PI / 2
                val sep = if (sameDir) abs(a.rho - b.rho) else abs(a.rho + b.rho)
                if (sep >= minPairSeparation) {
                    parallelPairs.add(a to b)
                }
            }
        }

        for (i in 0 until parallelPairs.size) {
            val (a1, a2) = parallelPairs[i]
            for (j in i + 1 until parallelPairs.size) {
                val (b1, b2) = parallelPairs[j]
                var dTheta = abs(a1.thetaRad - b1.thetaRad)
                if (dTheta > PI / 2) dTheta = (PI - dTheta).toFloat()
                if (dTheta < 0.95f) continue // < ~54 deg -> not perpendicular enough

                val p1 = intersectLines(a1, b1) ?: continue
                val p2 = intersectLines(a1, b2) ?: continue
                val p3 = intersectLines(a2, b2) ?: continue
                val p4 = intersectLines(a2, b1) ?: continue

                val marginX = 0.03f * width
                val marginY = 0.03f * height
                val pts = listOf(p1, p2, p3, p4)
                if (pts.any {
                        it.x < -marginX || it.x > width - 1f + marginX ||
                            it.y < -marginY || it.y > height - 1f + marginY
                    }
                ) {
                    continue
                }
                result.add(
                    floatArrayOf(
                        p1.x.coerceIn(0f, width - 1f), p1.y.coerceIn(0f, height - 1f),
                        p2.x.coerceIn(0f, width - 1f), p2.y.coerceIn(0f, height - 1f),
                        p3.x.coerceIn(0f, width - 1f), p3.y.coerceIn(0f, height - 1f),
                        p4.x.coerceIn(0f, width - 1f), p4.y.coerceIn(0f, height - 1f)
                    )
                )
            }
        }
        return result
    }

    private fun intersectLines(a: HoughLine, b: HoughLine): Point2D? {
        val cosA = cos(a.thetaRad.toDouble())
        val sinA = sin(a.thetaRad.toDouble())
        val cosB = cos(b.thetaRad.toDouble())
        val sinB = sin(b.thetaRad.toDouble())
        val det = cosA * sinB - sinA * cosB
        if (abs(det) < 1e-4) return null
        val x = (sinB * a.rho - sinA * b.rho) / det
        val y = (-cosB * a.rho + cosA * b.rho) / det
        if (!x.isFinite() || !y.isFinite()) return null
        return Point2D(x.toFloat(), y.toFloat())
    }

    /** Andrew's monotone chain convex hull. */
    private fun convexHull(points: List<Point2D>): List<Point2D> {
        if (points.size <= 3) return points
        val sorted = points.sortedWith(compareBy<Point2D> { it.x }.thenBy { it.y })
        val unique = ArrayList<Point2D>(sorted.size)
        for (pt in sorted) {
            if (unique.isEmpty() ||
                abs(unique.last().x - pt.x) > 0.5f ||
                abs(unique.last().y - pt.y) > 0.5f
            ) {
                unique.add(pt)
            }
        }
        if (unique.size <= 3) return unique

        fun cross(o: Point2D, a: Point2D, b: Point2D): Float =
            (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x)

        val lower = ArrayList<Point2D>()
        for (pt in unique) {
            while (lower.size >= 2 && cross(lower[lower.size - 2], lower.last(), pt) <= 0f) {
                lower.removeAt(lower.size - 1)
            }
            lower.add(pt)
        }
        val upper = ArrayList<Point2D>()
        for (i in unique.indices.reversed()) {
            val pt = unique[i]
            while (upper.size >= 2 && cross(upper[upper.size - 2], upper.last(), pt) <= 0f) {
                upper.removeAt(upper.size - 1)
            }
            upper.add(pt)
        }
        lower.removeAt(lower.size - 1)
        upper.removeAt(upper.size - 1)
        lower.addAll(upper)
        return lower
    }

    /** Visvalingam-Whyatt reduction of a convex hull down to 4 vertices. */
    private fun simplifyPolygonToQuad(hull: List<Point2D>): List<Point2D>? {
        if (hull.size < 4) return null
        if (hull.size == 4) return hull
        val pts = hull.toMutableList()
        while (pts.size > 4) {
            var minIndex = 0
            var minArea = Float.MAX_VALUE
            val n = pts.size
            for (i in 0 until n) {
                val prev = pts[(i - 1 + n) % n]
                val curr = pts[i]
                val next = pts[(i + 1) % n]
                val area = abs(
                    (curr.x - prev.x) * (next.y - prev.y) -
                        (curr.y - prev.y) * (next.x - prev.x)
                )
                if (area < minArea) {
                    minArea = area
                    minIndex = i
                }
            }
            pts.removeAt(minIndex)
        }
        return pts
    }

    /**
     * Orders 4 corners clockwise in screen coordinates starting with top-left
     * (TL, TR, BR, BL) and rejects non-convex or degenerate quads.
     */
    private fun canonicalizeQuad(raw: FloatArray): FloatArray? {
        if (raw.size != 8) return null
        val pts = List(4) { i -> Point2D(raw[i * 2], raw[i * 2 + 1]) }
        val cx = pts.sumOf { it.x.toDouble() } / 4.0
        val cy = pts.sumOf { it.y.toDouble() } / 4.0

        val cw = pts.sortedBy { atan2(it.y - cy, it.x - cx) }
        var tlIndex = 0
        var bestSum = Float.MAX_VALUE
        for (i in 0 until 4) {
            val sum = cw[i].x + cw[i].y
            if (sum < bestSum) {
                bestSum = sum
                tlIndex = i
            }
        }
        val ordered = List(4) { i -> cw[(tlIndex + i) % 4] }

        // Must be strictly convex in clockwise screen order (cross > 0).
        for (i in 0 until 4) {
            val a = ordered[i]
            val b = ordered[(i + 1) % 4]
            val c = ordered[(i + 2) % 4]
            val cross = (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x)
            if (cross <= 0f) return null
        }

        return floatArrayOf(
            ordered[0].x, ordered[0].y,
            ordered[1].x, ordered[1].y,
            ordered[2].x, ordered[2].y,
            ordered[3].x, ordered[3].y
        )
    }

    /**
     * Scores a canonical quad on geometry, edge support along all 4 sides, and
     * interior-vs-exterior contrast. Rejects frame-hugging leaks and noise.
     */
    private fun scoreQuad(
        quad: FloatArray,
        luminance: IntArray,
        gradMag: IntArray,
        width: Int,
        height: Int,
        preferBright: Boolean
    ): Double {
        val count = width * height
        val area = polygonArea(quad)
        if (area < count * 0.05f || area > count * 0.96f) return -1.0

        val minSide = 0.14f * min(width, height)
        for (i in 0 until 4) {
            val next = (i + 1) % 4
            val sideLen = hypot(
                (quad[next * 2] - quad[i * 2]).toDouble(),
                (quad[next * 2 + 1] - quad[i * 2 + 1]).toDouble()
            ).toFloat()
            if (sideLen < minSide) return -1.0

            // Interior angle check (cosine in [-0.79, 0.79] -> ~38..142 deg).
            val prev = (i + 3) % 4
            val ax = quad[prev * 2] - quad[i * 2]
            val ay = quad[prev * 2 + 1] - quad[i * 2 + 1]
            val bx = quad[next * 2] - quad[i * 2]
            val by = quad[next * 2 + 1] - quad[i * 2 + 1]
            val denom = hypot(ax.toDouble(), ay.toDouble()) *
                hypot(bx.toDouble(), by.toDouble())
            if (denom < 1e-3) return -1.0
            val cosAngle = ((ax * bx + ay * by) / denom).coerceIn(-1.0, 1.0)
            val angleDeg = acos(cosAngle) * 180.0 / PI
            if (angleDeg < 38.0 || angleDeg > 142.0) return -1.0
        }

        // Measure edge coverage (fraction of samples along each side with real
        // gradient support) so crossing lines cannot inflate an average and
        // evenly-shadowed real boundaries score just as cleanly as bright ones.
        var minCoverage = 1.0
        var sumCoverage = 0.0
        var borderHuggingSides = 0
        val samplesPerSide = 24
        val searchRadius = 2
        val edgeFloor = 28

        for (i in 0 until 4) {
            val next = (i + 1) % 4
            val x1 = quad[i * 2]
            val y1 = quad[i * 2 + 1]
            val x2 = quad[next * 2]
            val y2 = quad[next * 2 + 1]

            if ((x1 <= 2f && x2 <= 2f) ||
                (x1 >= width - 3f && x2 >= width - 3f) ||
                (y1 <= 2f && y2 <= 2f) ||
                (y1 >= height - 3f && y2 >= height - 3f)
            ) {
                borderHuggingSides++
            }

            var hits = 0
            for (s in 1 until samplesPerSide) {
                val t = s.toFloat() / samplesPerSide
                val px = (x1 + (x2 - x1) * t).roundToInt().coerceIn(0, width - 1)
                val py = (y1 + (y2 - y1) * t).roundToInt().coerceIn(0, height - 1)
                var localMax = 0
                val yStart = max(0, py - searchRadius)
                val yEnd = min(height - 1, py + searchRadius)
                val xStart = max(0, px - searchRadius)
                val xEnd = min(width - 1, px + searchRadius)
                for (yy in yStart..yEnd) {
                    val row = yy * width
                    for (xx in xStart..xEnd) {
                        val m = gradMag[row + xx]
                        if (m > localMax) localMax = m
                    }
                }
                if (localMax >= edgeFloor) hits++
            }
            val coverage = hits.toDouble() / (samplesPerSide - 1)
            minCoverage = min(minCoverage, coverage)
            sumCoverage += coverage
        }

        // Reject leaked regions and quads with poorly supported sides.
        if (borderHuggingSides >= 4) return -1.0
        if (borderHuggingSides >= 3 && minCoverage < 0.70) return -1.0

        val meanCoverage = sumCoverage / 4.0
        if (minCoverage < 0.45 || meanCoverage < 0.60) return -1.0

        // Sample contrast just inside vs outside the center of each edge.
        val cx = (quad[0] + quad[2] + quad[4] + quad[6]) / 4f
        val cy = (quad[1] + quad[3] + quad[5] + quad[7]) / 4f
        var contrastBonus = 0.0
        var contrastSamples = 0
        for (i in 0 until 4) {
            val next = (i + 1) % 4
            val mx = (quad[i * 2] + quad[next * 2]) / 2f
            val my = (quad[i * 2 + 1] + quad[next * 2 + 1]) / 2f
            val dx = cx - mx
            val dy = cy - my
            val dist = hypot(dx.toDouble(), dy.toDouble()).toFloat()
            if (dist < 12f) continue
            val ux = dx / dist * 8f
            val uy = dy / dist * 8f
            val inX = (mx + ux).roundToInt().coerceIn(0, width - 1)
            val inY = (my + uy).roundToInt().coerceIn(0, height - 1)
            val outX = (mx - ux).roundToInt()
            val outY = (my - uy).roundToInt()
            if (outX in 0 until width && outY in 0 until height) {
                val diff = luminance[inY * width + inX] - luminance[outY * width + outX]
                contrastBonus += if (preferBright) diff.toDouble() else abs(diff).toDouble()
                contrastSamples++
            }
        }
        val avgContrast = if (contrastSamples > 0) (contrastBonus / contrastSamples).coerceAtLeast(0.0) else 0.0

        val areaFraction = area / count.toDouble()
        val contrastNorm = (avgContrast / 60.0).coerceIn(0.0, 1.0)
        return minCoverage * 50.0 +
            meanCoverage * 30.0 +
            contrastNorm * 10.0 +
            areaFraction * 20.0 -
            borderHuggingSides * 8.0
    }

    private fun morphClose(
        src: IntArray,
        width: Int,
        height: Int,
        radius: Int
    ): IntArray = separableFilter(separableFilter(src, width, height, radius, isMax = true), width, height, radius, isMax = false)

    private fun morphOpen(
        src: IntArray,
        width: Int,
        height: Int,
        radius: Int
    ): IntArray = separableFilter(separableFilter(src, width, height, radius, isMax = false), width, height, radius, isMax = true)

    private fun separableFilter(
        src: IntArray,
        width: Int,
        height: Int,
        radius: Int,
        isMax: Boolean
    ): IntArray {
        val temp = IntArray(width * height)
        for (y in 0 until height) {
            val row = y * width
            for (x in 0 until width) {
                var best = if (isMax) 0 else 255
                val x0 = max(0, x - radius)
                val x1 = min(width - 1, x + radius)
                for (xx in x0..x1) {
                    val v = src[row + xx]
                    best = if (isMax) max(best, v) else min(best, v)
                }
                temp[row + x] = best
            }
        }
        val out = IntArray(width * height)
        for (y in 0 until height) {
            val row = y * width
            val y0 = max(0, y - radius)
            val y1 = min(height - 1, y + radius)
            for (x in 0 until width) {
                var best = if (isMax) 0 else 255
                for (yy in y0..y1) {
                    val v = temp[yy * width + x]
                    best = if (isMax) max(best, v) else min(best, v)
                }
                out[row + x] = best
            }
        }
        return out
    }

    private fun erodeBinary(mask: ByteArray, width: Int, height: Int): ByteArray {
        val out = ByteArray(mask.size)
        for (y in 1 until height - 1) {
            val row = y * width
            for (x in 1 until width - 1) {
                val i = row + x
                if (mask[i].toInt() == 1 &&
                    mask[i - 1].toInt() == 1 &&
                    mask[i + 1].toInt() == 1 &&
                    mask[i - width].toInt() == 1 &&
                    mask[i + width].toInt() == 1
                ) {
                    out[i] = 1
                }
            }
        }
        return out
    }

    private fun boxBlur3x3(src: IntArray, width: Int, height: Int): IntArray {
        val out = src.copyOf()
        for (y in 1 until height - 1) {
            val row = y * width
            for (x in 1 until width - 1) {
                val sum = src[row - width + x - 1] + src[row - width + x] + src[row - width + x + 1] +
                    src[row + x - 1] + src[row + x] + src[row + x + 1] +
                    src[row + width + x - 1] + src[row + width + x] + src[row + width + x + 1]
                out[row + x] = sum / 9
            }
        }
        return out
    }

    private fun sobelMagnitude(src: IntArray, width: Int, height: Int): IntArray {
        val mag = IntArray(width * height)
        for (y in 1 until height - 1) {
            val row = y * width
            for (x in 1 until width - 1) {
                val gx = -src[row - width + x - 1] + src[row - width + x + 1] -
                    2 * src[row + x - 1] + 2 * src[row + x + 1] -
                    src[row + width + x - 1] + src[row + width + x + 1]
                val gy = -src[row - width + x - 1] - 2 * src[row - width + x] -
                    src[row - width + x + 1] + src[row + width + x - 1] +
                    2 * src[row + width + x] + src[row + width + x + 1]
                mag[row + x] = abs(gx) + abs(gy)
            }
        }
        return mag
    }

    private fun polygonArea(quad: FloatArray): Float {
        var area = 0f
        for (index in 0 until 4) {
            val next = (index + 1) % 4
            area += quad[index * 2] * quad[next * 2 + 1] -
                quad[next * 2] * quad[index * 2 + 1]
        }
        return abs(area) / 2f
    }

    private fun meanLuminance(
        luminance: IntArray,
        width: Int,
        left: Int,
        top: Int,
        right: Int,
        bottom: Int
    ): Double {
        if (right <= left || bottom <= top) return 0.0
        var sum = 0L
        var samples = 0
        for (y in top until bottom) {
            val row = y * width
            for (x in left until right) {
                sum += luminance[row + x]
                samples++
            }
        }
        return if (samples == 0) 0.0 else sum.toDouble() / samples
    }

    private fun borderLuminance(
        luminance: IntArray,
        width: Int,
        height: Int
    ): Double {
        // Thin 2.5% outer ring so near-full-frame pages do not skew the border.
        val band = max(2, min(width, height) / 40)
        var sum = 0L
        var samples = 0

        fun add(x: Int, y: Int) {
            sum += luminance[y * width + x]
            samples++
        }

        for (y in 0 until band) {
            for (x in 0 until width) {
                add(x, y)
                add(x, height - 1 - y)
            }
        }
        for (x in 0 until band) {
            for (y in band until height - band) {
                add(x, y)
                add(width - 1 - x, y)
            }
        }
        return if (samples == 0) 0.0 else sum.toDouble() / samples
    }

    /** Otsu's between-class variance threshold for an 8-bit histogram. */
    private fun otsuThreshold(histogram: IntArray, total: Int): Int {
        if (total <= 0) return 127
        var sum = 0.0
        for (value in 0..255) sum += value.toDouble() * histogram[value]

        var sumBackground = 0.0
        var weightBackground = 0
        var maxVariance = -1.0
        var threshold = 127

        for (value in 0..255) {
            weightBackground += histogram[value]
            if (weightBackground == 0) continue
            val weightForeground = total - weightBackground
            if (weightForeground == 0) break
            sumBackground += value.toDouble() * histogram[value]
            val meanBackground = sumBackground / weightBackground
            val meanForeground = (sum - sumBackground) / weightForeground
            val difference = meanBackground - meanForeground
            val variance = weightBackground.toDouble() * weightForeground *
                difference * difference
            if (variance > maxVariance) {
                maxVariance = variance
                threshold = value
            }
        }
        return threshold
    }

    // ----------------------------------------------------------------
    // Page filters (strip-processed for low memory on Galaxy A01)
    // ----------------------------------------------------------------

    private fun applyFilter(bitmap: Bitmap, filter: String) {
        when (filter) {
            FILTER_GRAYSCALE -> applyGrayscale(bitmap)
            FILTER_BLACK_WHITE -> applyBlackAndWhite(bitmap)
            FILTER_ENHANCED -> applyEnhanced(bitmap)
            else -> Unit
        }
    }

    private fun applyGrayscale(bitmap: Bitmap) {
        val width = bitmap.width
        val height = bitmap.height
        val strip = IntArray(width * min(STRIP_ROWS, height))
        var y = 0
        while (y < height) {
            val rows = min(STRIP_ROWS, height - y)
            val count = width * rows
            bitmap.getPixels(strip, 0, width, 0, y, width, rows)
            for (index in 0 until count) {
                val color = strip[index]
                val red = (color ushr 16) and 0xFF
                val green = (color ushr 8) and 0xFF
                val blue = color and 0xFF
                val value = (red * 299 + green * 587 + blue * 114) / 1000
                strip[index] = (0xFF shl 24) or (value shl 16) or (value shl 8) or value
            }
            bitmap.setPixels(strip, 0, width, 0, y, width, rows)
            y += rows
        }
    }

    /**
     * Crisp black text on white paper using a 4x-downscaled local integral
     * mean paired with a global Otsu dark-ink floor. This cleans shadowed and
     * unevenly lit pages without turning shadowed paper black, while keeping
     * solid dark headers filled.
     */
    private fun applyBlackAndWhite(bitmap: Bitmap) {
        val width = bitmap.width
        val height = bitmap.height
        val total = width * height
        val strip = IntArray(width * min(STRIP_ROWS, height))
        val histogram = IntArray(256)

        val gw = max(1, (width + 3) / 4)
        val gh = max(1, (height + 3) / 4)
        val gridSum = LongArray(gw * gh)
        val gridCount = IntArray(gw * gh)

        var y = 0
        while (y < height) {
            val rows = min(STRIP_ROWS, height - y)
            bitmap.getPixels(strip, 0, width, 0, y, width, rows)
            for (ry in 0 until rows) {
                val py = y + ry
                val gy = min(gh - 1, py / 4)
                val rowOff = ry * width
                val gRowOff = gy * gw
                for (px in 0 until width) {
                    val color = strip[rowOff + px]
                    val red = (color ushr 16) and 0xFF
                    val green = (color ushr 8) and 0xFF
                    val blue = color and 0xFF
                    val lum = (red * 299 + green * 587 + blue * 114) / 1000
                    histogram[lum]++
                    val gIdx = gRowOff + min(gw - 1, px / 4)
                    gridSum[gIdx] += lum.toLong()
                    gridCount[gIdx]++
                }
            }
            y += rows
        }

        val globalOtsu = otsuThreshold(histogram, total)
        val darkInkFloor = min(95, (globalOtsu * 0.50).toInt())

        val prefix = LongArray((gw + 1) * (gh + 1))
        val pStride = gw + 1
        for (gy in 0 until gh) {
            var rowAcc = 0L
            for (gx in 0 until gw) {
                val gIdx = gy * gw + gx
                val meanCell = if (gridCount[gIdx] > 0) gridSum[gIdx] / gridCount[gIdx] else 128L
                rowAcc += meanCell
                prefix[(gy + 1) * pStride + gx + 1] = prefix[gy * pStride + gx + 1] + rowAcc
            }
        }

        val windowRadius = max(3, min(gw, gh) / 20)
        y = 0
        while (y < height) {
            val rows = min(STRIP_ROWS, height - y)
            bitmap.getPixels(strip, 0, width, 0, y, width, rows)
            for (ry in 0 until rows) {
                val py = y + ry
                val gy = min(gh - 1, py / 4)
                val y1 = max(0, gy - windowRadius)
                val y2 = min(gh - 1, gy + windowRadius)
                val rowOff = ry * width
                for (px in 0 until width) {
                    val gx = min(gw - 1, px / 4)
                    val x1 = max(0, gx - windowRadius)
                    val x2 = min(gw - 1, gx + windowRadius)

                    val area = (x2 - x1 + 1) * (y2 - y1 + 1)
                    val sum = prefix[(y2 + 1) * pStride + x2 + 1] -
                        prefix[y1 * pStride + x2 + 1] -
                        prefix[(y2 + 1) * pStride + x1] +
                        prefix[y1 * pStride + x1]
                    val localMean = sum.toFloat() / area

                    val color = strip[rowOff + px]
                    val red = (color ushr 16) and 0xFF
                    val green = (color ushr 8) and 0xFF
                    val blue = color and 0xFF
                    val lum = (red * 299 + green * 587 + blue * 114) / 1000

                    val isInk = (lum < localMean * 0.84f && (localMean - lum) > 10f) ||
                        lum <= darkInkFloor
                    val value = if (isInk) 0x00 else 0xFF
                    strip[rowOff + px] =
                        (0xFF shl 24) or (value shl 16) or (value shl 8) or value
                }
            }
            bitmap.setPixels(strip, 0, width, 0, y, width, rows)
            y += rows
        }
    }

    /**
     * Contrast stretch anchored on the 2nd and 98th luminance percentiles with a
     * mild S-curve LUT applied as a luminance offset across all channels.
     */
    private fun applyEnhanced(bitmap: Bitmap) {
        val width = bitmap.width
        val height = bitmap.height
        val total = width * height
        val strip = IntArray(width * min(STRIP_ROWS, height))
        val histogram = IntArray(256)

        var y = 0
        while (y < height) {
            val rows = min(STRIP_ROWS, height - y)
            val count = width * rows
            bitmap.getPixels(strip, 0, width, 0, y, width, rows)
            for (index in 0 until count) {
                val color = strip[index]
                val red = (color ushr 16) and 0xFF
                val green = (color ushr 8) and 0xFF
                val blue = color and 0xFF
                val value = (red * 299 + green * 587 + blue * 114) / 1000
                histogram[value]++
            }
            y += rows
        }

        val lower = percentile(histogram, total, 0.02)
        val upper = percentile(histogram, total, 0.98)
        val range = upper - lower
        if (range < 12) return

        val lut = IntArray(256)
        for (value in 0..255) {
            val t = ((value - lower).toDouble() / range).coerceIn(0.0, 1.0)
            val smooth = t * t * (3.0 - 2.0 * t)
            val curved = 0.75 * t + 0.25 * smooth
            val stretched = (curved * 255.0).roundToInt().coerceIn(0, 255)
            lut[value] = stretched - value
        }

        y = 0
        while (y < height) {
            val rows = min(STRIP_ROWS, height - y)
            val count = width * rows
            bitmap.getPixels(strip, 0, width, 0, y, width, rows)
            for (index in 0 until count) {
                val color = strip[index]
                val red = (color ushr 16) and 0xFF
                val green = (color ushr 8) and 0xFF
                val blue = color and 0xFF
                val value = (red * 299 + green * 587 + blue * 114) / 1000
                val delta = lut[value]
                val newRed = (red + delta).coerceIn(0, 255)
                val newGreen = (green + delta).coerceIn(0, 255)
                val newBlue = (blue + delta).coerceIn(0, 255)
                strip[index] = (0xFF shl 24) or
                    (newRed shl 16) or (newGreen shl 8) or newBlue
            }
            bitmap.setPixels(strip, 0, width, 0, y, width, rows)
            y += rows
        }
    }

    private fun percentile(histogram: IntArray, total: Int, fraction: Double): Int {
        val target = (total * fraction).toLong()
        var cumulative = 0L
        for (value in 0..255) {
            cumulative += histogram[value]
            if (cumulative >= target) return value
        }
        return 255
    }

    /** Writes a filtered, screen-sized copy of [sourcePath] for the editor. */
    private fun imageFilterPreview(
        sourcePath: String?,
        outputPath: String?,
        filter: String,
        width: Int
    ): String? {
        if (sourcePath.isNullOrBlank() || outputPath.isNullOrBlank()) return null
        if (filter == FILTER_ORIGINAL) return sourcePath
        val source = decodeSized(
            sourcePath,
            width.coerceIn(240, 1600),
            mutable = true
        ) ?: return null
        return try {
            applyFilter(source, filter)
            writeJpeg(source, outputPath, 86)
        } catch (_: Throwable) {
            null
        } finally {
            source.recycle()
        }
    }

    /**
     * Decodes [sourcePath] down to a bounded, EXIF-upright bitmap using
     * `inSampleSize`, then a single `Canvas` transform to the target size.
     * Detection and previews therefore never allocate a full-resolution buffer.
     */
    private fun decodeSized(
        sourcePath: String,
        maxDimension: Int,
        mutable: Boolean = true
    ): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(sourcePath, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null

        val orientation = readExifOrientation(sourcePath)
        val swapsAxes = isOrientationSwappingAxes(orientation)

        var sampleSize = 1
        val longest = max(bounds.outWidth, bounds.outHeight)
        while (longest / (sampleSize * 2) >= maxDimension) {
            sampleSize *= 2
        }

        var decoded: Bitmap? = null
        for (attempt in 0..2) {
            val options = BitmapFactory.Options().apply {
                inSampleSize = sampleSize
                inPreferredConfig = Bitmap.Config.ARGB_8888
                inMutable = mutable
            }
            try {
                decoded = BitmapFactory.decodeFile(sourcePath, options)
                break
            } catch (_: OutOfMemoryError) {
                sampleSize *= 2
            }
        }
        val raw = decoded ?: return null

        val orientedW = (if (swapsAxes) raw.height else raw.width).toFloat()
        val orientedH = (if (swapsAxes) raw.width else raw.height).toFloat()
        val longestSide = max(orientedW, orientedH)
        val needsScale = longestSide > maxDimension
        val needsRotate = orientation != ExifInterface.ORIENTATION_NORMAL &&
            orientation != ExifInterface.ORIENTATION_UNDEFINED

        if (!needsScale && !needsRotate) {
            if (!mutable || raw.isMutable) return raw
        }

        val ratio = if (needsScale) maxDimension.toFloat() / longestSide else 1f
        val targetWidth = (orientedW * ratio).roundToInt().coerceAtLeast(1)
        val targetHeight = (orientedH * ratio).roundToInt().coerceAtLeast(1)

        return try {
            val result = Bitmap.createBitmap(
                targetWidth,
                targetHeight,
                Bitmap.Config.ARGB_8888
            )
            val matrix = buildExifMatrix(
                raw.width.toFloat(),
                raw.height.toFloat(),
                orientation
            )
            if (needsScale) {
                matrix.postScale(ratio, ratio)
            }
            Canvas(result).drawBitmap(
                raw,
                matrix,
                Paint(Paint.FILTER_BITMAP_FLAG)
            )
            result
        } catch (_: Throwable) {
            null
        } finally {
            raw.recycle()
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
