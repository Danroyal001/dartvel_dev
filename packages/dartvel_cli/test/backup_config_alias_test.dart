// One backup configuration: dartvel.backup. The infra key that used to
// install a pg_dump timer of its own is read in its place when dartvel.backup
// is not set, so a project that only declared it keeps its schedule and
// retention, now taken by the application's own engine.
import 'package:dartvel_cli/src/generators/backend_generator.dart';
import 'package:test/test.dart';

void main() {
  test('production\'s database.backup becomes dartvel.backup', () {
    final Map<String, Object?>? config = dvLegacyInfraBackup(<String, Object?>{
      'staging': <String, Object?>{
        'database': <String, Object?>{
          'backup': <String, Object?>{'schedule': '0 1 * * *', 'retain': '7d'},
        },
      },
      'production': <String, Object?>{
        'database': <String, Object?>{
          'backup': <String, Object?>{'schedule': '0 3 * * *', 'retain': '30d'},
        },
      },
    });
    expect(config, isNotNull);
    expect(config!['schedule'], '0 3 * * *');
    expect(config['max_age_days'], 30);
    // Daily for 30 days: thirty backups, so age removes them, not the count.
    expect(config['keep'], 30);
  });

  test('the only environment that declares one is read', () {
    final Map<String, Object?>? config = dvLegacyInfraBackup(<String, Object?>{
      'staging': <String, Object?>{
        'database': <String, Object?>{
          'backup': <String, Object?>{'schedule': '0 */6 * * *', 'retain': '2d'},
        },
      },
    });
    expect(config!['keep'], 8);
    expect(config['max_age_days'], 2);
  });

  test('two environments and no production is no guess', () {
    expect(
      dvLegacyInfraBackup(<String, Object?>{
        'staging': <String, Object?>{
          'database': <String, Object?>{
            'backup': <String, Object?>{'schedule': '0 1 * * *', 'retain': '7d'},
          },
        },
        'eu': <String, Object?>{
          'database': <String, Object?>{
            'backup': <String, Object?>{'schedule': '0 2 * * *', 'retain': '7d'},
          },
        },
      }),
      isNull,
    );
    expect(dvLegacyInfraBackup(null), isNull);
  });
}
