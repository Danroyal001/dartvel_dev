@DVCommand.group(name: 'cache', description: 'Inspect and revalidate the Dartvel cache.')
library;

import 'dart:io';

import 'package:dartvel_core/dartvel.dart'
    show DVCacheTags, DVCommand, DVDatabaseCacheAdapter, DVTestHarness, SqliteDVDatabaseAdapter;
import 'package:dartvel_core/framework.dart' show DVCommandUsageError;

import 'dv_command_adapter.dart';

/// `dartvel cache`: its subcommands are @DVCommand functions, registered from
/// the generated table.
class CacheCommand extends DVCommandGroupAdapter {
  CacheCommand()
      : super(
          'cache',
          'Inspect and revalidate the Dartvel cache.',
          <String>['cache clear', 'cache revalidate', 'cache inspect', 'cache purge'].map(dvGeneratedCommand),
        );
}

/// Cache tags live in the memory of whichever process registered them, so a
/// separate CLI invocation cannot see a running application's tags. Saying so
/// is better than printing "no keys were tagged", which reads as a finding.
const String _tagScopeNote =
    'Note: cache tags are held in the process that registered them, so this '
    'reflects the CLI process only, not a running application.';

/// Opens the persistent cache table shared with an application.
Future<SqliteDVDatabaseAdapter> _openDatabase(String path) async {
  if (!File(path).existsSync()) {
    throw DVCommandUsageError(
      'No database exists at "$path".',
      usage: 'Pass --database with the path the application configured for '
          'DVDatabaseCacheAdapter.',
    );
  }
  return SqliteDVDatabaseAdapter.file(path);
}

@DVCommand(name: 'cache clear', description: 'Clear a persistent cache, or local cache tag metadata.')
// ignore: unused_element -- read by the generator, never called here.
Future<void> _cacheClear({
  @DVCommand.option(help: 'Path to the SQLite database backing DVDatabaseCacheAdapter.') String? database,
  @DVCommand.option(help: 'Cache table name, when it was customised.') String table = 'dartvel_cache',
}) =>
    dvCacheClear(database, table);

/// `dartvel cache clear`.
Future<void> dvCacheClear(String? path, String table) async {
  if (path == null) {
    const DVTestHarness().resetCacheTags();
    stdout
      ..writeln('Cleared cache tag metadata.')
      ..writeln(_tagScopeNote)
      ..writeln(
        'To clear a persistent cache, pass --database with its path.',
      );
    return;
  }

  final database = await _openDatabase(path);
  try {
    // Going through the adapter validates the table name as a plain SQL
    // identifier and creates the table when it is absent, so a fresh cache
    // reports "0 entries" instead of raising a raw SQLite error.
    await DVDatabaseCacheAdapter(database, tableName: table).initialize();
    final removed = await database.execute('DELETE FROM $table');
    stdout.writeln('Cleared $removed cache entr'
        '${removed == 1 ? 'y' : 'ies'} from "$table" in $path.');
  } finally {
    database.close();
  }
}

@DVCommand(name: 'cache revalidate', description: 'Revalidate a cache tag and print affected keys.', invocation: 'dartvel cache revalidate [arguments]')
// ignore: unused_element -- read by the generator, never called here.
void _cacheRevalidate(List<String> tag) => dvCacheRevalidate(tag);

/// `dartvel cache revalidate <tag>`.
void dvCacheRevalidate(List<String> args) {
  if (args.length != 1 || args.single.trim().isEmpty) {
    throw DVCommandUsageError('Provide a cache tag to revalidate.', withDescription: true);
  }
  final tag = args.single.trim();
  final keys = const DVCacheTags().revalidateTag(tag).toList()..sort();
  if (keys.isEmpty) {
    stdout
      ..writeln('No cache keys were tagged with "$tag".')
      ..writeln(_tagScopeNote);
    return;
  }
  stdout.writeln('Revalidated "$tag"; affected keys:');
  for (final key in keys) {
    stdout.writeln(key);
  }
}

@DVCommand(name: 'cache inspect', description: 'Inspect cache keys attached to a tag.', invocation: 'dartvel cache inspect [arguments]')
// ignore: unused_element -- read by the generator, never called here.
void _cacheInspect(List<String> tag) => dvCacheInspect(tag);

/// `dartvel cache inspect <tag>`.
void dvCacheInspect(List<String> args) {
  if (args.length != 1 || args.single.trim().isEmpty) {
    throw DVCommandUsageError('Provide a cache tag to inspect.', withDescription: true);
  }
  final tag = args.single.trim();
  final keys = const DVCacheTags().keysForTag(tag).toList()..sort();
  if (keys.isEmpty) {
    stdout
      ..writeln('No cache keys are tagged with "$tag".')
      ..writeln(_tagScopeNote);
    return;
  }
  for (final key in keys) {
    stdout.writeln(key);
  }
}

@DVCommand(name: 'cache purge', description: 'Remove expired entries from a persistent cache, reclaiming space.')
// ignore: unused_element -- read by the generator, never called here.
Future<void> _cachePurge({
  @DVCommand.option(help: 'Path to the SQLite database backing DVDatabaseCacheAdapter.') String? database,
  String table = 'dartvel_cache',
}) =>
    dvCachePurge(database, table);

/// `dartvel cache purge`.
Future<void> dvCachePurge(String? path, String table) async {
  if (path == null) {
    throw DVCommandUsageError('Provide --database with the path to the persistent cache.', withDescription: true);
  }

  final database = await _openDatabase(path);
  try {
    final removed = await DVDatabaseCacheAdapter(database, tableName: table).purgeExpired();
    stdout.writeln('Purged $removed expired entr'
        '${removed == 1 ? 'y' : 'ies'}.');
  } finally {
    database.close();
  }
}
