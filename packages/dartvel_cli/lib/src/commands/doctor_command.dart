import 'dv_command_adapter.dart';

export '../doctor/doctor.dart' show DartvelDoctor, deepLinkDoctorTargets, doctorTargets;

/// `dartvel doctor`, declared with @DVCommand in `src/doctor/doctor.dart` and
/// registered from the generated table.
///
/// [root] is the project checked by `--modules`, `--target` and
/// `--conventions`; the current directory when null.
class DoctorCommand extends DVCommandAdapter {
  DoctorCommand({String? root})
      : super(dvGeneratedCommand('doctor'), presets: <String, Object>{if (root != null) 'root': root});
}
