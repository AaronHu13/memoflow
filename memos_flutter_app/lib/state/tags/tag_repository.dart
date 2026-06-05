import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/app_database.dart';
import '../../data/db/app_database_write_dao.dart';
import '../../data/db/db_write_protocol.dart';
import '../../data/db/tag_db_persistence.dart';
import '../../data/models/tag.dart';
import '../../data/models/tag_snapshot.dart';
import '../system/database_provider.dart';

final tagRepositoryProvider = Provider<TagRepository>((ref) {
  return TagRepository(
    db: ref.watch(databaseProvider),
  );
});

class TagRepository {
  TagRepository({
    required AppDatabase db,
    AppDatabaseWriteDao? writeDao,
  }) : _db = db,
       _writeDao = writeDao ?? AppDatabaseWriteDao(db: db);

  final AppDatabase _db;
  final AppDatabaseWriteDao _writeDao;
  static const Object _unsetParent = Object();

  Future<List<TagEntity>> listTags() async {
    final sqlite = await _db.db;
    return TagDbPersistence.listTags(sqlite);
  }

  Future<TagEntity?> getTagByPath(String path) async {
    final sqlite = await _db.db;
    return TagDbPersistence.getTagByPath(sqlite, path);
  }

  Future<Object?> executeWriteEnvelopeLocally(DbWriteEnvelope envelope) async {
    if (envelope.commandType != tagRepositoryWriteCommandType) {
      throw UnsupportedError('Unsupported tag repository command type.');
    }
    return _executeWriteOperationLocally(
      operation: envelope.operation,
      payload: envelope.payload,
    );
  }

  Future<Object?> _executeWriteOperationLocally({
    required String operation,
    required Map<String, dynamic> payload,
  }) async {
    switch (operation) {
      case 'createTag':
        return createTag(
          name: payload['name'] as String? ?? '',
          parentId: _readInt(payload['parentId']),
          pinned: payload['pinned'] == true,
          colorHex: payload['colorHex'] as String?,
        ).then((value) => value.toJson());
      case 'updateTag':
        final hasParent = payload.containsKey('parentId');
        return updateTag(
          id: _readInt(payload['id']) ?? 0,
          name: payload['name'] as String?,
          parentId: hasParent ? _readInt(payload['parentId']) : _unsetParent,
          pinned: payload.containsKey('pinned')
              ? payload['pinned'] == true
              : null,
          colorHex: payload['colorHex'] as String?,
        ).then((value) => value.toJson());
      case 'deleteTag':
        await deleteTag(_readInt(payload['id']) ?? 0);
        return null;
      case 'applySnapshot':
        final rawSnapshot = payload['snapshot'];
        if (rawSnapshot is! Map) {
          throw const FormatException('Missing tag snapshot payload.');
        }
        await applySnapshot(
          TagSnapshot.fromJson(
            Map<Object?, Object?>.from(rawSnapshot).map<String, dynamic>(
              (key, value) => MapEntry(key.toString(), value),
            ),
          ),
        );
        return null;
      default:
        throw UnsupportedError(
          'Unsupported tag repository operation: $operation',
        );
    }
  }

  Future<TagEntity> createTag({
    required String name,
    int? parentId,
    bool pinned = false,
    String? colorHex,
  }) async {
    return _writeDao.createTag(
      name: name,
      parentId: parentId,
      pinned: pinned,
      colorHex: colorHex,
    );
  }

  Future<TagEntity> updateTag({
    required int id,
    String? name,
    Object? parentId = _unsetParent,
    bool? pinned,
    String? colorHex,
  }) async {
    return _writeDao.updateTag(
      id: id,
      name: name,
      parentId: identical(parentId, _unsetParent)
          ? AppDatabaseWriteDao.noParentChange
          : parentId,
      pinned: pinned,
      colorHex: colorHex,
    );
  }

  Future<void> deleteTag(int id) async {
    await _writeDao.deleteTag(id);
  }

  Future<TagSnapshot> readSnapshot() async {
    final sqlite = await _db.db;
    return TagDbPersistence.readSnapshot(sqlite);
  }

  Future<void> applySnapshot(TagSnapshot snapshot) async {
    await _writeDao.applyTagSnapshot(snapshot);
  }

  int? _readInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }
}
