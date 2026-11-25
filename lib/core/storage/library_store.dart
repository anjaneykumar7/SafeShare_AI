import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../platform/platform_services.dart';

/// A redacted output the user explicitly chose to keep. Originals are never
/// stored in the library.
class LibraryItem {
  const LibraryItem({
    required this.id,
    required this.name,
    required this.mimeType,
    required this.sizeBytes,
    required this.createdAt,
    required this.redactions,
    required this.verified,
  });

  final String id;
  final String name;
  final String mimeType;
  final int sizeBytes;
  final DateTime createdAt;
  final int redactions;
  final bool verified;

  bool get isImage => mimeType.startsWith('image/');
  bool get isPdf => mimeType == 'application/pdf';

  Map<String, Object> toJson() => {
        'id': id,
        'name': name,
        'mime': mimeType,
        'size': sizeBytes,
        'at': createdAt.toIso8601String(),
        'redactions': redactions,
        'verified': verified,
      };

  static LibraryItem? fromJson(Map<String, Object?> j) {
    final at = DateTime.tryParse('${j['at']}');
    if (at == null) return null;
    return LibraryItem(
      id: '${j['id']}',
      name: '${j['name']}',
      mimeType: '${j['mime']}',
      sizeBytes: (j['size'] as num?)?.toInt() ?? 0,
      createdAt: at,
      redactions: (j['redactions'] as num?)?.toInt() ?? 0,
      verified: j['verified'] == true,
    );
  }
}

class LibraryState {
  const LibraryState(this.items, {required this.persistent});
  final List<LibraryItem> items;
  final bool persistent;

  int get totalBytes => items.fold(0, (s, i) => s + i.sizeBytes);
}

class LibraryStore extends Cubit<LibraryState> {
  LibraryStore(this._prefs, this._storage)
      : super(LibraryState(const [], persistent: _storage.persistent)) {
    if (_storage.persistent) _load();
  }

  static const _key = 'library.v1';
  final SharedPreferences _prefs;
  final LibraryStorage _storage;

  void _load() {
    final raw = _prefs.getString(_key);
    if (raw == null) return;
    try {
      final items = (jsonDecode(raw) as List)
          .map((e) => LibraryItem.fromJson((e as Map).cast<String, Object?>()))
          .whereType<LibraryItem>()
          .toList();
      emit(LibraryState(items, persistent: _storage.persistent));
    } catch (_) {}
  }

  Future<void> _persist() async {
    if (!_storage.persistent) return;
    await _prefs.setString(_key, jsonEncode(state.items.map((e) => e.toJson()).toList()));
  }

  Future<LibraryItem> add({
    required String name,
    required String mimeType,
    required Uint8List bytes,
    required int redactions,
    required bool verified,
  }) async {
    final item = LibraryItem(
      id: 'lib_${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      mimeType: mimeType,
      sizeBytes: bytes.length,
      createdAt: DateTime.now(),
      redactions: redactions,
      verified: verified,
    );
    await _storage.put(item.id, bytes);
    emit(LibraryState([item, ...state.items], persistent: _storage.persistent));
    await _persist();
    return item;
  }

  Future<Uint8List?> read(LibraryItem item) => _storage.get(item.id);

  Future<void> remove(LibraryItem item) async {
    await _storage.delete(item.id);
    emit(LibraryState(state.items.where((i) => i.id != item.id).toList(),
        persistent: _storage.persistent));
    await _persist();
  }

  Future<void> clear() async {
    await _storage.clear();
    emit(LibraryState(const [], persistent: _storage.persistent));
    await _prefs.remove(_key);
  }
}
