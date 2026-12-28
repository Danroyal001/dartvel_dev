/// The application's login on a database server the provisioner installs:
/// read from `DATABASE_URL`, checked before anything reaches a host.
library;

import '../database/connection.dart';

/// Hosts that mean "this machine" in a `DATABASE_URL`.
const Set<String> dvInfraLocalDatabaseHosts = <String>{
  'localhost',
  '127.0.0.1',
  '::1',
  '[::1]',
};

/// Whether [host] names the machine the application runs on.
bool dvInfraIsLocalDatabaseHost(String? host) =>
    host != null && dvInfraLocalDatabaseHosts.contains(host.toLowerCase());

/// The engine the provisioner installs for a manifest's adapter: `postgres`
/// for postgres, `mariadb` for mysql and mariadb (the server Debian and
/// Ubuntu both ship, and the one the MySQL client speaks to), null for
/// sqlite, which is a file and has no server.
String? dvInfraDatabaseEngine(String adapter) => switch (adapter) {
  'postgres' => 'postgres',
  'mysql' || 'mariadb' => 'mariadb',
  _ => null,
};

/// The role, database and password one `DATABASE_URL` names.
///
/// [toString] never prints the password, and neither does any refusal
/// [dvInfraDatabaseLogin] throws.
final class DVInfraDatabaseLogin {
  const DVInfraDatabaseLogin({
    required this.engine,
    required this.host,
    required this.user,
    required this.database,
    required this.password,
  });

  /// `postgres` or `mariadb`.
  final String engine;
  final String host;
  final String user;
  final String database;
  final String password;

  @override
  String toString() => 'DVInfraDatabaseLogin($engine $user@$host/$database)';
}

/// A role or database name the provisioner will write into SQL: letters,
/// digits and underscores, starting with a letter or underscore, short
/// enough for both engines. Anything else is refused rather than quoted.
final RegExp dvInfraDatabaseName = RegExp(r'^[A-Za-z_][A-Za-z0-9_]{0,62}$');

/// Reads [url] as the login for a server of [engine] on this host.
///
/// Throws [FormatException] naming what is wrong, never quoting the URL
/// (it carries the password).
DVInfraDatabaseLogin dvInfraDatabaseLogin(String url, {required String engine}) {
  final DVDatabaseConnection connection;
  try {
    connection = DVDatabaseConnection.parse(url);
  } on FormatException catch (e) {
    throw FormatException('DATABASE_URL: ${e.message}');
  }
  final String want = switch (connection.engine) {
    DVDatabaseEngine.postgres => 'postgres',
    DVDatabaseEngine.mysql => 'mariadb',
    DVDatabaseEngine.sqlite => 'sqlite',
  };
  if (want != engine) {
    throw FormatException(
      'DATABASE_URL is a ${connection.engine.name} URL and the manifest '
      'installs $engine',
    );
  }
  if (!dvInfraIsLocalDatabaseHost(connection.host)) {
    throw FormatException(
      'DATABASE_URL names ${connection.host}, not this host, so a server '
      'installed here would never be used. Point it at localhost, or set '
      'database.server: external',
    );
  }
  final String? user = connection.user;
  if (user == null || !dvInfraDatabaseName.hasMatch(user)) {
    throw const FormatException(
      'DATABASE_URL must name a user of letters, digits and underscores for '
      'the provisioner to create',
    );
  }
  if (!dvInfraDatabaseName.hasMatch(connection.database)) {
    throw const FormatException(
      'DATABASE_URL must name a database of letters, digits and underscores '
      'for the provisioner to create',
    );
  }
  if (user == 'postgres' || user == 'root') {
    throw FormatException(
      'DATABASE_URL logs in as $user, the server\'s own administrator. The '
      'application gets a role of its own; name another user',
    );
  }
  final String? password = connection.password;
  if (password == null || password.isEmpty) {
    throw const FormatException(
      'DATABASE_URL has no password, and the role the provisioner creates '
      'needs one: the server accepts this host\'s TCP logins by password',
    );
  }
  if (password.contains('\n') || password.contains('\r') || password.contains('\u0000')) {
    throw const FormatException(
      'the DATABASE_URL password contains a line break or NUL, which cannot '
      'be handed to the server intact',
    );
  }
  return DVInfraDatabaseLogin(
    engine: engine,
    host: connection.host,
    user: user,
    database: connection.database,
    password: password,
  );
}
