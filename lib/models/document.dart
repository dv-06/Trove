/// Where a document came from.
enum DocumentSource {
  /// Captured with the device camera inside TROVE's scanner.
  scanned('scanned', 'Scanned'),

  /// A PDF or image that already existed on the device.
  imported('imported', 'Imported');

  const DocumentSource(this.key, this.label);

  final String key;
  final String label;

  static DocumentSource fromKey(String? key) {
    return key == imported.key ? imported : scanned;
  }
}

/// One stored document.
///
/// The row holds metadata only: the PDF itself lives on the filesystem and is
/// referenced by [filePath]. Large binary blobs are deliberately never written
/// into SQLite.
class TroveDocument {
  const TroveDocument({
    required this.id,
    required this.name,
    required this.filePath,
    required this.category,
    required this.createdAt,
    required this.updatedAt,
    required this.pageCount,
    required this.sizeBytes,
    required this.source,
    this.thumbnailPath,
  });

  final String id;
  final String name;
  final String filePath;
  final String category;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int pageCount;
  final int sizeBytes;
  final DocumentSource source;
  final String? thumbnailPath;

  TroveDocument copyWith({
    String? name,
    String? filePath,
    String? category,
    DateTime? updatedAt,
    int? pageCount,
    int? sizeBytes,
    DocumentSource? source,
    String? thumbnailPath,
  }) {
    return TroveDocument(
      id: id,
      name: name ?? this.name,
      filePath: filePath ?? this.filePath,
      category: category ?? this.category,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      pageCount: pageCount ?? this.pageCount,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      source: source ?? this.source,
      thumbnailPath: thumbnailPath ?? this.thumbnailPath,
    );
  }

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'id': id,
      'name': name,
      'file_path': filePath,
      'category': category,
      'created_at': createdAt.millisecondsSinceEpoch,
      'updated_at': updatedAt.millisecondsSinceEpoch,
      'page_count': pageCount,
      'size_bytes': sizeBytes,
      'source': source.key,
      'thumbnail_path': thumbnailPath,
    };
  }

  static TroveDocument fromMap(Map<String, Object?> map) {
    return TroveDocument(
      id: map['id']! as String,
      name: map['name']! as String,
      filePath: map['file_path']! as String,
      category: (map['category'] as String?) ?? 'others',
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (map['created_at'] as int?) ?? 0,
      ),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (map['updated_at'] as int?) ?? 0,
      ),
      pageCount: (map['page_count'] as int?) ?? 1,
      sizeBytes: (map['size_bytes'] as int?) ?? 0,
      source: DocumentSource.fromKey(map['source'] as String?),
      thumbnailPath: map['thumbnail_path'] as String?,
    );
  }
}
