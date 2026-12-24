/// Database: the `DV.Database` facade.
///
/// No database adapter is here, and no SQL: data is written through the
/// generated data models, and which database they reach is configuration --
/// `DATABASE_URL`, or `dartvel.database` in pubspec.yaml.
library dartvel_database;

export 'package:dartvel_flutter/dartvel_flutter.dart'
    show DV, DVDatabase, DVCacheAdapter;
