import 'package:flutter/foundation.dart';

import '../logs/log_manager.dart';
import 'db_write_protocol.dart';
import 'serialized_workspace_write_runner.dart';

abstract class WorkspaceWriteHost {
  Future<T> execute<T>({
    required DbWriteEnvelope envelope,
    required Future<Object?> Function() localExecute,
    required T Function(Object? raw) decode,
  });
}

class SerializingWorkspaceWriteHost implements WorkspaceWriteHost {
  static const int _debugQueueWaitLogThresholdMs = 200;
  static const int _debugExecutionLogThresholdMs = 500;

  SerializingWorkspaceWriteHost({
    required SerializedWorkspaceWriteRunner runner,
  }) : _runner = runner;

  final SerializedWorkspaceWriteRunner _runner;

  @override
  Future<T> execute<T>({
    required DbWriteEnvelope envelope,
    required Future<Object?> Function() localExecute,
    required T Function(Object? raw) decode,
  }) async {
    final queueKey = '${envelope.workspaceKey}|${envelope.dbName}';
    final totalStopwatch = Stopwatch()..start();
    final executionStopwatch = Stopwatch();
    var queueWaitMs = 0;

    try {
      final result = await _runner.run<Object?>(queueKey, () async {
        queueWaitMs = totalStopwatch.elapsedMilliseconds;
        executionStopwatch.start();
        try {
          return await localExecute();
        } finally {
          executionStopwatch.stop();
        }
      });
      final decoded = decode(result);
      final executionMs = executionStopwatch.elapsedMilliseconds;
      final shouldLogCompletedWrite =
          !kDebugMode ||
          queueWaitMs >= _debugQueueWaitLogThresholdMs ||
          executionMs >= _debugExecutionLogThresholdMs;
      if (shouldLogCompletedWrite) {
        LogManager.instance.info(
          'DB write: completed',
          context: <String, Object?>{
            'requestId': envelope.requestId,
            'workspaceKey': envelope.workspaceKey,
            'dbName': envelope.dbName,
            'originRole': envelope.originRole,
            'commandType': envelope.commandType,
            'operation': envelope.operation,
            'queueWaitMs': queueWaitMs,
            'executionMs': executionMs,
            'totalMs': totalStopwatch.elapsedMilliseconds,
          },
        );
      }
      return decoded;
    } catch (error, stackTrace) {
      LogManager.instance.warn(
        'DB write: failed',
        error: error,
        stackTrace: stackTrace,
        context: <String, Object?>{
          'requestId': envelope.requestId,
          'workspaceKey': envelope.workspaceKey,
          'dbName': envelope.dbName,
          'originRole': envelope.originRole,
          'commandType': envelope.commandType,
          'operation': envelope.operation,
          'queueWaitMs': queueWaitMs,
          'executionMs': executionStopwatch.elapsedMilliseconds,
          'totalMs': totalStopwatch.elapsedMilliseconds,
        },
      );
      rethrow;
    } finally {
      totalStopwatch.stop();
    }
  }
}
