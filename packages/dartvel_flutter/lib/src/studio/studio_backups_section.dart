part of 'studio_server.dart';

/// Backups: the copies this server keeps of its data and files, taking one
/// now, checking one, putting one back, and when they are taken.
///
/// Each backup has its own address, `<mount>/backups/<id>`, which opens it
/// here with what can be done to it. Putting one back is staged and switched
/// in when the server next starts, because the database cannot be swapped
/// under a server that has it open; a server run by a supervisor is
/// restarted from here to finish it.
class _DVStudioBackupsSection extends StatefulWidget {
  const _DVStudioBackupsSection({
    required this.client,
    this.backup,
    this.onSelect,
  });

  final DVStudioClient client;

  /// The backup the address names, open in the panel.
  final String? backup;
  final void Function(String id)? onSelect;

  @override
  State<_DVStudioBackupsSection> createState() =>
      _DVStudioBackupsSectionState();
}

class _DVStudioBackupsSectionState extends State<_DVStudioBackupsSection> {
  Map<String, Object?>? _report;
  String? _error;
  String? _notice;
  bool _noticeIsProblem = false;
  bool _working = false;

  // The settings form.
  String _time = '03:00';
  String _schedule = core.DVBackupSettings.defaultSchedule;
  String _keep = '${core.DVBackupSettings.defaultKeep}';
  String _maxAgeDays = '';
  bool _enabled = true;
  int _formVersion = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  /// `HH:MM` for a daily schedule, or null for any other.
  static String? _dailyTime(String schedule) {
    final List<String> f = schedule.trim().split(RegExp(r'\s+'));
    if (f.length != 5 || f[2] != '*' || f[3] != '*' || f[4] != '*') return null;
    final int? minute = int.tryParse(f[0]);
    final int? hour = int.tryParse(f[1]);
    if (minute == null || hour == null) return null;
    return '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
  }

  Future<void> _load() async {
    try {
      final Map<String, Object?> report = await widget.client.backups();
      if (!mounted) return;
      final Map<Object?, Object?> settings =
          (report['settings'] as Map?) ?? const <Object?, Object?>{};
      setState(() {
        _report = report;
        _error = null;
        _schedule = '${settings['schedule'] ?? core.DVBackupSettings.defaultSchedule}';
        _time = _dailyTime(_schedule) ?? _time;
        _keep = '${settings['keep'] ?? core.DVBackupSettings.defaultKeep}';
        _maxAgeDays = settings['maxAgeDays'] == null ? '' : '${settings['maxAgeDays']}';
        _enabled = settings['enabled'] != false;
        _formVersion++;
      });
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  void _say(String message, {bool problem = false}) {
    if (!mounted) return;
    setState(() {
      _notice = message;
      _noticeIsProblem = problem;
    });
  }

  Future<void> _step(Future<void> Function() run) async {
    if (_working) return;
    setState(() => _working = true);
    try {
      await run();
    } on DVStudioRemoteError catch (error) {
      _say(error.message, problem: true);
    } catch (error) {
      _say('$error', problem: true);
    } finally {
      if (mounted) setState(() => _working = false);
      await _load();
    }
  }

  Future<void> _backUpNow() => _step(() async {
        _say('Backing up…');
        final String id = await widget.client.backUpNow();
        _say('Backed up and checked: it restores. ($id)');
        widget.onSelect?.call(id);
      });

  Future<void> _check(String id) => _step(() async {
        _say('Checking…');
        final ({bool ok, List<String> problems}) check =
            await widget.client.verifyBackup(id);
        if (check.ok) {
          _say('Every file in this backup is as it was taken, and it restores.');
        } else {
          _say('This backup cannot be trusted: ${check.problems.join(' ')}',
              problem: true);
        }
      });

  Future<void> _putBack(String id, String taken) async {
    final bool? sure = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialog) => AlertDialog(
        title: DVText('Put back the backup from $taken?'),
        content: DVBox.list(<Widget>[
          DVStudioStyle.body('Everything saved since then is replaced: the '
              'data and the files go back to how they were at $taken.'),
          DVStudioStyle.body('What is live now is kept beside it, not deleted. '
              'The switch happens when the server next starts.'),
        ], spacing: DVStudioStyle.space2, crossAlign: .start),
        actions: <Widget>[
          DVStudioControl(
            key: const ValueKey<String>('dv-studio-backup-restore-cancel'),
            label: 'Keep what is live',
            enabled: true,
            onTap: () => Navigator.of(dialog).pop(false),
          ),
          DVStudioControl(
            key: const ValueKey<String>('dv-studio-backup-restore-confirm'),
            label: 'Put this backup back',
            primary: true,
            enabled: true,
            onTap: () => Navigator.of(dialog).pop(true),
          ),
        ],
      ),
    );
    if (sure != true) return;
    await _step(() async {
      _say('Checking and getting it ready…');
      await widget.client.restoreBackup(id);
      _say('Ready. The backup from $taken switches in when the server next '
          'starts.');
    });
  }

  Future<void> _restart() => _step(() async {
        await widget.client.restartServer();
        _say('The server is restarting to put the backup back. This page '
            'reloads its list in a few seconds.');
        await Future<void>.delayed(const Duration(seconds: 6));
      });

  Future<void> _saveSettings() => _step(() async {
        final String? daily = _dailyTime(_schedule);
        String schedule = _schedule;
        if (daily != null || _schedule == core.DVBackupSettings.defaultSchedule) {
          final RegExpMatch? m =
              RegExp(r'^\s*(\d{1,2}):(\d{2})\s*$').firstMatch(_time);
          if (m == null ||
              int.parse(m.group(1)!) > 23 ||
              int.parse(m.group(2)!) > 59) {
            _say('Write the time as hours and minutes, 24-hour: 03:00 or 22:30.',
                problem: true);
            return;
          }
          schedule = '${int.parse(m.group(2)!)} ${int.parse(m.group(1)!)} * * *';
        }
        await widget.client.saveBackupSettings(<String, Object?>{
          'schedule': schedule,
          'keep': int.tryParse(_keep.trim()) ?? _keep,
          'maxAgeDays': _maxAgeDays.trim().isEmpty
              ? null
              : int.tryParse(_maxAgeDays.trim()) ?? _maxAgeDays,
          'enabled': _enabled,
        });
        _say('Saved.');
      });

  @override
  Widget build(BuildContext context) {
    final Map<String, Object?>? report = _report;
    final List<Map<String, Object?>> backups = <Map<String, Object?>>[
      for (final Object? b in (report?['backups'] as List?) ?? const <Object?>[])
        if (b is Map) b.cast<String, Object?>(),
    ];
    final Object? verified = report?['lastVerifiedRestore'];
    return Column(
      crossAxisAlignment: .stretch,
      children: <Widget>[
        DVStudioStyle.panelHeader(
          title: 'Backups',
          subtitle: report == null || report['available'] != true
              ? null
              : '${backups.length} kept · '
                  '${verified == null ? 'none checked yet' : 'last checked ${_momentText(verified)}'}',
          actions: <Widget>[
            DVStudioIconButton(
              key: const ValueKey<String>('dv-studio-backups-refresh'),
              icon: Icons.refresh,
              tooltip: 'Refresh',
              onTap: () => unawaited(_load()),
            ),
          ],
        ),
        Expanded(
          child: report == null
              ? (_error == null
                  ? DVStudioStyle.placeholder('Loading backups…')
                  : DVStudioStyle.emptyState(
                      icon: Icons.cloud_off_outlined,
                      title: 'The server did not answer',
                      message: '$_error',
                    ))
              : report['available'] != true
                  ? DVStudioStyle.emptyState(
                      icon: Icons.backup_outlined,
                      title: 'No backups on this server',
                      message: '${report['reason'] ?? ''}',
                    )
                  : SingleChildScrollView(
                      padding: const .all(DVStudioStyle.space5),
                      child: _body(report, backups),
                    ),
        ),
      ],
    );
  }

  Widget _body(Map<String, Object?> report, List<Map<String, Object?>> backups) {
    final Object? pending = report['pendingRestore'];
    final Map<String, Object?>? open = backups
        .where((Map<String, Object?> b) => b['id'] == widget.backup)
        .firstOrNull;
    return Column(
      crossAxisAlignment: .stretch,
      children: <Widget>[
        if (_notice != null) ...<Widget>[
          DVStudioStyle.banner(
            tone: _noticeIsProblem ? DVStudioStyle.danger : DVStudioStyle.success,
            icon: _noticeIsProblem ? Icons.error_outline : Icons.check_circle_outline,
            child: Text(_notice!,
                style: DVStudioStyle.bannerText(
                    _noticeIsProblem ? DVStudioStyle.danger : DVStudioStyle.success)),
          ),
          const SizedBox(height: DVStudioStyle.space4),
        ],
        if (pending != null) ...<Widget>[
          DVStudioStyle.banner(
            tone: DVStudioStyle.warning,
            icon: Icons.restore,
            child: Column(
              crossAxisAlignment: .start,
              children: <Widget>[
                Text(
                  report['canRestart'] == true
                      ? 'A backup is ready to be put back. It switches in when '
                          'the server restarts.'
                      : 'A backup is ready to be put back. It switches in when '
                          'the server is next started; restart it the way it '
                          'was started.',
                  style: DVStudioStyle.bannerText(DVStudioStyle.warning),
                ),
                if (report['canRestart'] == true) ...<Widget>[
                  const SizedBox(height: DVStudioStyle.space2),
                  DVStudioControl(
                    key: const ValueKey<String>('dv-studio-backups-restart'),
                    label: 'Restart the server now',
                    enabled: !_working,
                    onTap: () => unawaited(_restart()),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: DVStudioStyle.space4),
        ],
        Wrap(
          spacing: DVStudioStyle.space3,
          runSpacing: DVStudioStyle.space2,
          crossAxisAlignment: .center,
          children: <Widget>[
            DVStudioControl(
              key: const ValueKey<String>('dv-studio-backups-now'),
              label: _working ? 'Working…' : 'Back up now',
              icon: Icons.backup_outlined,
              primary: true,
              enabled: !_working,
              onTap: () => unawaited(_backUpNow()),
            ),
            DVStudioStyle.caption(
              'Backs up the data and every stored file, then checks the copy '
              'restores.',
            ),
          ],
        ),
        const SizedBox(height: DVStudioStyle.space5),
        if (open != null) ...<Widget>[
          _openBackup(open),
          const SizedBox(height: DVStudioStyle.space5),
        ],
        DVStudioStyle.heading('Kept backups'),
        const SizedBox(height: DVStudioStyle.space2),
        if (backups.isEmpty)
          DVStudioStyle.body('No backup has been taken yet. Back up now, or '
              'wait for the schedule below.')
        else
          _DVStudioTable(
            headers: const <String>['Taken', 'Holds', 'Size'],
            fitColumns: const <int>{0, 2},
            rowKeys: <Key>[
              for (final Map<String, Object?> b in backups)
                ValueKey<String>('dv-studio-backup-${b['id']}'),
            ],
            selected: open == null ? null : backups.indexOf(open),
            onTap: (int i) => widget.onSelect?.call('${backups[i]['id']}'),
            rows: <List<String>>[
              for (final Map<String, Object?> b in backups)
                <String>[
                  _momentText(b['createdAt']),
                  core.dvBackupContents(b),
                  core.dvBackupSize((b['size'] as num?)?.toInt() ?? 0),
                ],
            ],
          ),
        const SizedBox(height: DVStudioStyle.space6),
        _settingsForm(),
      ],
    );
  }

  Widget _openBackup(Map<String, Object?> backup) {
    final String id = '${backup['id']}';
    final String taken = _momentText(backup['createdAt']);
    return DVStudioStyle.card(
      selected: true,
      child: Column(
        crossAxisAlignment: .stretch,
        children: <Widget>[
          DVStudioStyle.heading('Backup from $taken'),
          const SizedBox(height: DVStudioStyle.space1),
          DVStudioStyle.caption(
              '${core.dvBackupContents(backup)} · '
              '${core.dvBackupSize((backup['size'] as num?)?.toInt() ?? 0)}'),
          const SizedBox(height: DVStudioStyle.space3),
          Wrap(
            spacing: DVStudioStyle.space3,
            runSpacing: DVStudioStyle.space2,
            children: <Widget>[
              DVStudioControl(
                key: ValueKey<String>('dv-studio-backup-check-$id'),
                label: 'Check it restores',
                icon: Icons.fact_check_outlined,
                enabled: !_working,
                onTap: () => unawaited(_check(id)),
              ),
              DVStudioControl(
                key: ValueKey<String>('dv-studio-backup-restore-$id'),
                label: 'Put this backup back',
                icon: Icons.restore,
                enabled: !_working,
                onTap: () => unawaited(_putBack(id, taken)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _settingsForm() {
    final bool daily = _dailyTime(_schedule) != null;
    return DVStudioStyle.card(
      child: Column(
        key: ValueKey<int>(_formVersion),
        crossAxisAlignment: .stretch,
        children: <Widget>[
          DVStudioStyle.heading('When backups are taken'),
          const SizedBox(height: DVStudioStyle.space1),
          DVStudioStyle.caption(core.dvBackupScheduleText(_schedule)),
          const SizedBox(height: DVStudioStyle.space3),
          DVStudioSwitch(
            key: const ValueKey<String>('dv-studio-backups-enabled'),
            label: 'Scheduled backups ${_enabled ? 'on' : 'off'}',
            on: _enabled,
            onTap: () => setState(() => _enabled = !_enabled),
            builder: (BuildContext context, bool on, Color track) => Row(
              mainAxisSize: .min,
              children: <Widget>[
                _backupsTrack(context, on, track),
                const SizedBox(width: DVStudioStyle.space2),
                DVStudioStyle.body(on ? 'Scheduled backups on' : 'Scheduled backups off'),
              ],
            ),
          ),
          const SizedBox(height: DVStudioStyle.space3),
          if (daily)
            DVStudioTextInput(
              key: const ValueKey<String>('dv-studio-backups-time'),
              label: 'Every day at',
              semanticLabel: 'Every day at, 24-hour server time',
              value: _time,
              placeholder: '03:00',
              onChanged: (String value) => _time = value,
            )
          else
            DVStudioTextInput(
              key: const ValueKey<String>('dv-studio-backups-schedule'),
              label: 'Schedule',
              semanticLabel: 'Schedule, as minute hour day month weekday',
              value: _schedule,
              code: true,
              onChanged: (String value) => _schedule = value,
            ),
          const SizedBox(height: DVStudioStyle.space3),
          DVStudioTextInput(
            key: const ValueKey<String>('dv-studio-backups-keep'),
            label: 'Keep the newest',
            semanticLabel: 'How many backups to keep',
            value: _keep,
            onChanged: (String value) => _keep = value,
          ),
          const SizedBox(height: DVStudioStyle.space3),
          DVStudioTextInput(
            key: const ValueKey<String>('dv-studio-backups-max-age'),
            label: 'Remove after (days)',
            semanticLabel: 'Remove backups older than this many days; empty keeps them by count only',
            placeholder: 'Keep by count only',
            value: _maxAgeDays,
            onChanged: (String value) => _maxAgeDays = value,
          ),
          const SizedBox(height: DVStudioStyle.space4),
          Align(
            alignment: Alignment.centerLeft,
            child: DVStudioControl(
              key: const ValueKey<String>('dv-studio-backups-save'),
              label: 'Save',
              primary: true,
              enabled: !_working,
              onTap: () => unawaited(_saveSettings()),
            ),
          ),
        ],
      ),
    );
  }
}

/// The track drawn for the backups switch: the shape every Studio switch has.
Widget _backupsTrack(BuildContext context, bool on, Color track) => AnimatedContainer(
      duration: dvMotionDuration(context, const Duration(milliseconds: 120)),
      width: 36,
      height: 20,
      padding: const .all(2),
      alignment: on ? Alignment.centerRight : Alignment.centerLeft,
      decoration: BoxDecoration(
        color: track,
        borderRadius: .circular(99),
      ),
      child: Container(
        width: 16,
        height: 16,
        decoration: const BoxDecoration(
          color: Color(0xFFFFFFFF),
          shape: BoxShape.circle,
          boxShadow: DVStudioStyle.shadow,
        ),
      ),
    );
