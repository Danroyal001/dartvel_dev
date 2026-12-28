/// Studio's Translations screen: the words of the application in every
/// language it speaks, what each language is missing, and changes made here
/// that the running app shows without a rebuild.
///
/// `<mount>/translations` lists the languages, `<mount>/translations/<locale>`
/// lists that language's texts beside the default language's, and
/// `<mount>/translations/<locale>/<key>` edits one. A change that drops or
/// renames a placeholder the original has is refused by the server, with the
/// reason shown here. A language moves in and out as an ARB file, the format
/// translators' tools already read.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;

import '../../dartvel_flutter.dart';

/// The Translations screen. [object] is `<locale>` or `<locale>/<key>`, or
/// null for the list of languages; [onSelect] opens one, which moves the
/// address.
class DVStudioTranslationsSection extends StatefulWidget {
  const DVStudioTranslationsSection({
    super.key,
    required this.client,
    this.object,
    required this.onSelect,
  });

  final DVStudioClient client;
  final String? object;
  final void Function(String? object) onSelect;

  @override
  State<DVStudioTranslationsSection> createState() =>
      _DVStudioTranslationsSectionState();
}

class _DVStudioTranslationsSectionState
    extends State<DVStudioTranslationsSection> {
  Map<String, Object?>? _summary;
  Map<String, Object?>? _language;
  String? _problem;
  String? _notice;
  bool _busy = false;
  String _newLocale = '';
  String _filter = '';
  bool _onlyMissing = false;
  String _draft = '';
  String? _draftKey;
  String _arb = '';
  String? _exported;

  String? get _locale {
    final String? object = widget.object;
    if (object == null || object.isEmpty) return null;
    final int slash = object.indexOf('/');
    return slash < 0 ? object : object.substring(0, slash);
  }

  String? get _key {
    final String? object = widget.object;
    final int slash = object?.indexOf('/') ?? -1;
    return slash < 0 ? null : object!.substring(slash + 1);
  }

  static String _path(List<String> segments) =>
      'api/translations${segments.map((String s) => '/${Uri.encodeComponent(s)}').join()}';

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(DVStudioTranslationsSection old) {
    super.didUpdateWidget(old);
    if (old.object != widget.object) {
      _exported = null;
      _notice = null;
      if (_locale != (old.object?.split('/').first)) unawaited(_load());
    }
  }

  String _message(DVStudioReply reply) {
    final Object? body = reply.body;
    return body is Map && body['message'] != null
        ? '${body['message']}'
        : 'The server answered ${reply.status}.';
  }

  Future<void> _load() async {
    try {
      final DVStudioReply summary =
          await widget.client.transport('GET', _path(const <String>[]));
      final String? locale = _locale;
      final DVStudioReply? language = locale == null
          ? null
          : await widget.client.transport('GET', _path(<String>[locale]));
      if (!mounted) return;
      setState(() {
        _summary = summary.body is Map
            ? (summary.body! as Map).cast<String, Object?>()
            : <String, Object?>{};
        _language = language != null && language.status == 200 && language.body is Map
            ? (language.body! as Map).cast<String, Object?>()
            : null;
        _problem = summary.status != 200
            ? _message(summary)
            : language != null && language.status != 200
                ? _message(language)
                : null;
      });
    } on Object catch (error) {
      if (mounted) setState(() => _problem = '$error');
    }
  }

  /// Sends one write, shows what the server said, and reads the screen again.
  Future<void> _write(String method, String path,
      {Object? body, required String done, void Function()? onDone}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _problem = null;
      _notice = null;
    });
    try {
      final DVStudioReply reply =
          await widget.client.transport(method, path, body: body);
      if (!mounted) return;
      if (reply.status != 200) {
        setState(() => _problem = _message(reply));
        return;
      }
      final Object? answer = reply.body;
      String notice = done;
      if (answer is Map && answer['saved'] is num) {
        final Map<Object?, Object?> refused =
            answer['refused'] is Map ? answer['refused']! as Map : const <Object?, Object?>{};
        notice = '${answer['saved']} texts saved.'
            '${refused.isEmpty ? '' : ' Not saved: ${refused.entries.map((MapEntry<Object?, Object?> e) => '${e.key} (${e.value})').join('; ')}'}';
      }
      setState(() {
        _notice = notice;
        onDone?.call();
      });
      await _load();
    } on Object catch (error) {
      if (mounted) setState(() => _problem = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _export(String locale) async {
    final DVStudioReply reply =
        await widget.client.transport('GET', _path(<String>[locale, 'export']));
    if (!mounted) return;
    setState(() {
      _exported = reply.status == 200
          ? const JsonEncoder.withIndent('  ').convert(reply.body)
          : null;
      _problem = reply.status == 200 ? null : _message(reply);
    });
  }

  List<Map<String, Object?>> _list(Map<String, Object?>? from, String key) =>
      <Map<String, Object?>>[
        for (final Object? e in (from?[key] as List?) ?? const <Object?>[])
          if (e is Map) e.cast<String, Object?>(),
      ];

  @override
  Widget build(BuildContext context) {
    final Map<String, Object?>? summary = _summary;
    if (summary == null) return DVStudioStyle.placeholder(_problem ?? 'Loading…');
    final String? locale = _locale;
    final String? key = _key;
    return ColoredBox(
      color: DVStudioStyle.canvas,
      child: ListView(
        padding: const .all(DVStudioStyle.space6),
        children: <Widget>[
          if (_problem != null) ...<Widget>[
            DVStudioStyle.banner(
              tone: DVStudioStyle.danger,
              icon: Icons.error_outline,
              child: DVStudioStyle.body(_problem!, color: DVStudioStyle.danger),
            ),
            const SizedBox(height: DVStudioStyle.space3),
          ],
          if (_notice != null) ...<Widget>[
            DVStudioStyle.body(_notice!, color: DVStudioStyle.success),
            const SizedBox(height: DVStudioStyle.space3),
          ],
          ...locale == null
              ? _languages(summary)
              : key == null
                  ? _texts(locale)
                  : _editor(locale, key),
        ],
      ),
    );
  }

  List<Widget> _languages(Map<String, Object?> summary) {
    final List<Map<String, Object?>> locales = _list(summary, 'locales');
    return <Widget>[
      DVStudioStyle.title('Translations'),
      const SizedBox(height: DVStudioStyle.space1),
      DVStudioStyle.body(
        'The words of this app in every language it speaks. A change made here '
        'shows in the app at once, without a new build. A text missing in a '
        'language shows the default language\'s.',
        color: DVStudioStyle.muted,
      ),
      const SizedBox(height: DVStudioStyle.space4),
      if (locales.isEmpty)
        DVStudioStyle.body(
          'This app has no translations yet. Run dartvel i18n extract to '
          'collect its texts into lib/l10n, then build, and every language '
          'appears here.',
        )
      else
        DVStudioStyle.card(
          padding: const .all(DVStudioStyle.space2),
          child: Column(
            crossAxisAlignment: .stretch,
            children: <Widget>[
              for (final Map<String, Object?> l in locales)
                DVStudioListRow(
                  key: ValueKey<String>('dv-studio-translations-${l['locale']}'),
                  title: '${l['locale']}${l['default'] == true ? ' (default)' : ''}',
                  subtitle:
                      '${(l['keys'] as num? ?? 0) - (l['missing'] as num? ?? 0)} of ${l['keys'] ?? 0} written, '
                      '${l['missing'] ?? 0} missing, ${l['changed'] ?? 0} changed here'
                      '${l['compiled'] == true ? '' : ' · added here'}',
                  icon: Icons.translate,
                  onTap: () => widget.onSelect('${l['locale']}'),
                ),
            ],
          ),
        ),
      const SizedBox(height: DVStudioStyle.space5),
      DVStudioStyle.heading('Add a language'),
      const SizedBox(height: DVStudioStyle.space1),
      DVStudioStyle.caption('A language code such as fr, pt-BR, yo or zh-Hant.'),
      const SizedBox(height: DVStudioStyle.space2),
      Row(
        children: <Widget>[
          Expanded(
            child: DVStudioTextInput(
              key: const ValueKey<String>('dv-studio-translations-new-locale'),
              value: _newLocale,
              placeholder: 'Language code',
              semanticLabel: 'Language code to add',
              onChanged: (String v) => setState(() => _newLocale = v),
            ),
          ),
          const SizedBox(width: DVStudioStyle.space2),
          DVStudioControl(
            key: const ValueKey<String>('dv-studio-translations-add'),
            label: _busy ? 'Adding…' : 'Add language',
            icon: Icons.add,
            primary: true,
            enabled: !_busy && _newLocale.trim().isNotEmpty,
            onTap: () => unawaited(_write('POST', _path(const <String>[]),
                body: <String, Object?>{'locale': _newLocale.trim()},
                done: 'Added ${_newLocale.trim()}.',
                // The field empties for the next one; it only takes a new
                // value from outside once it no longer has the focus.
                onDone: () {
                  FocusManager.instance.primaryFocus?.unfocus();
                  _newLocale = '';
                })),
          ),
        ],
      ),
    ];
  }

  List<Widget> _texts(String locale) {
    final List<Map<String, Object?>> entries = _list(_language, 'entries');
    final String filter = _filter.toLowerCase();
    final List<Map<String, Object?>> shown = <Map<String, Object?>>[
      for (final Map<String, Object?> e in entries)
        if ((!_onlyMissing || e['missing'] == true) &&
            (filter.isEmpty ||
                '${e['key']} ${e['original'] ?? ''} ${e['text'] ?? ''}'
                    .toLowerCase()
                    .contains(filter)))
          e,
    ];
    final int missing = entries.where((Map<String, Object?> e) => e['missing'] == true).length;
    return <Widget>[
      Align(
        alignment: .centerLeft,
        child: DVStudioControl(
          key: const ValueKey<String>('dv-studio-translations-back'),
          label: 'All languages',
          icon: Icons.arrow_back,
          enabled: true,
          onTap: () => widget.onSelect(null),
        ),
      ),
      const SizedBox(height: DVStudioStyle.space3),
      DVStudioStyle.title('Translations: $locale'),
      const SizedBox(height: DVStudioStyle.space1),
      DVStudioStyle.body('${entries.length} texts, $missing missing.',
          color: DVStudioStyle.muted),
      const SizedBox(height: DVStudioStyle.space3),
      Wrap(
        spacing: DVStudioStyle.space2,
        runSpacing: DVStudioStyle.space2,
        crossAxisAlignment: .center,
        children: <Widget>[
          SizedBox(
            width: 280,
            child: DVStudioTextInput(
              key: const ValueKey<String>('dv-studio-translations-filter'),
              value: _filter,
              icon: Icons.search,
              placeholder: 'Find a text',
              semanticLabel: 'Find a text in $locale',
              onChanged: (String v) => setState(() => _filter = v),
            ),
          ),
          DVStudioControl(
            key: const ValueKey<String>('dv-studio-translations-only-missing'),
            label: _onlyMissing ? 'Show all texts' : 'Show only missing',
            icon: Icons.filter_list,
            enabled: true,
            onTap: () => setState(() => _onlyMissing = !_onlyMissing),
          ),
          DVStudioControl(
            key: const ValueKey<String>('dv-studio-translations-export'),
            label: 'Export as ARB',
            icon: Icons.download_outlined,
            enabled: true,
            onTap: () => unawaited(_export(locale)),
          ),
        ],
      ),
      if (_exported != null) ...<Widget>[
        const SizedBox(height: DVStudioStyle.space3),
        DVStudioStyle.card(
          padding: const .all(DVStudioStyle.space3),
          child: Column(
            crossAxisAlignment: .stretch,
            children: <Widget>[
              DVStudioStyle.caption(
                  'app_$locale.arb: give this to a translator, then import what they send back.'),
              const SizedBox(height: DVStudioStyle.space2),
              DVText(_exported!).modifier(
                  const DVModifier().fontFamily('monospace').fontSize(12).color(DVStudioStyle.ink)),
              const SizedBox(height: DVStudioStyle.space2),
              Align(
                alignment: .centerLeft,
                child: DVStudioControl(
                  key: const ValueKey<String>('dv-studio-translations-copy'),
                  label: 'Copy',
                  icon: Icons.copy,
                  enabled: true,
                  onTap: () {
                    unawaited(Clipboard.setData(ClipboardData(text: _exported!)));
                    setState(() => _notice = 'Copied app_$locale.arb.');
                  },
                ),
              ),
            ],
          ),
        ),
      ],
      const SizedBox(height: DVStudioStyle.space4),
      DVStudioStyle.card(
        padding: const .all(DVStudioStyle.space2),
        child: Column(
          crossAxisAlignment: .stretch,
          children: <Widget>[
            if (shown.isEmpty)
              Padding(
                padding: const .all(DVStudioStyle.space3),
                child: DVStudioStyle.body(
                    entries.isEmpty ? 'No texts yet.' : 'No text matches.'),
              ),
            for (final Map<String, Object?> e in shown)
              DVStudioListRow(
                key: ValueKey<String>('dv-studio-translations-key-${e['key']}'),
                title: '${e['key']}',
                subtitle: e['missing'] == true
                    ? 'Missing · original: ${e['original'] ?? ''}'
                    : '${e['change'] != null ? 'Changed here' : 'Built in'} · ${e['text']}',
                icon: e['missing'] == true
                    ? Icons.error_outline
                    : e['change'] != null
                        ? Icons.edit_outlined
                        : Icons.check,
                onTap: () => widget.onSelect('$locale/${e['key']}'),
              ),
          ],
        ),
      ),
      const SizedBox(height: DVStudioStyle.space5),
      DVStudioStyle.heading('Import an ARB file'),
      const SizedBox(height: DVStudioStyle.space1),
      DVStudioStyle.caption(
          'Paste the file a translator sent back. Texts that keep their '
          'placeholders are saved; the others are named and left as they are.'),
      const SizedBox(height: DVStudioStyle.space2),
      DVStudioTextInput(
        key: ValueKey<String>('dv-studio-translations-arb-$locale'),
        value: _arb,
        lines: 6,
        code: true,
        placeholder: '{"@@locale": "$locale", ...}',
        semanticLabel: 'ARB file for $locale',
        onChanged: (String v) => setState(() => _arb = v),
      ),
      const SizedBox(height: DVStudioStyle.space2),
      Align(
        alignment: .centerLeft,
        child: DVStudioControl(
          key: const ValueKey<String>('dv-studio-translations-import'),
          label: _busy ? 'Importing…' : 'Import',
          icon: Icons.upload_outlined,
          enabled: !_busy && _arb.trim().isNotEmpty,
          onTap: () => unawaited(_write('POST', _path(<String>[locale, 'import']),
              body: <String, Object?>{'arb': _arb}, done: 'Imported.')),
        ),
      ),
    ];
  }

  List<Widget> _editor(String locale, String key) {
    final Map<String, Object?>? entry = _list(_language, 'entries')
        .where((Map<String, Object?> e) => e['key'] == key)
        .firstOrNull;
    if (_language == null) return <Widget>[DVStudioStyle.caption('Loading…')];
    if (entry == null) {
      return <Widget>[DVStudioStyle.body('$locale has no text called $key.')];
    }
    if (_draftKey != '$locale/$key') {
      _draftKey = '$locale/$key';
      _draft = entry['missing'] == true ? '' : '${entry['text'] ?? ''}';
    }
    final List<Object?> placeholders =
        (entry['placeholders'] as List?) ?? const <Object?>[];
    Widget line(String label, Object? value) => value == null || '$value'.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const .only(bottom: DVStudioStyle.space2),
            child: Column(
              crossAxisAlignment: .start,
              children: <Widget>[
                DVStudioStyle.caption(label),
                DVStudioStyle.body('$value'),
              ],
            ),
          );
    return <Widget>[
      Align(
        alignment: .centerLeft,
        child: DVStudioControl(
          key: const ValueKey<String>('dv-studio-translations-back-to-language'),
          label: 'All texts in $locale',
          icon: Icons.arrow_back,
          enabled: true,
          onTap: () => widget.onSelect(locale),
        ),
      ),
      const SizedBox(height: DVStudioStyle.space3),
      DVStudioStyle.title(key),
      const SizedBox(height: DVStudioStyle.space1),
      DVStudioStyle.body(
          entry['missing'] == true
              ? 'Missing in $locale: readers see the original.'
              : entry['change'] != null
                  ? 'Changed here. The built-in text is kept, and comes back if you remove the change.'
                  : 'Built in.',
          color: DVStudioStyle.muted),
      const SizedBox(height: DVStudioStyle.space4),
      DVStudioStyle.card(
        padding: const .all(DVStudioStyle.space4),
        child: Column(
          crossAxisAlignment: .stretch,
          children: <Widget>[
            line('Original (default language)', entry['original']),
            line('Built in for $locale', entry['compiled']),
            if (placeholders.isNotEmpty)
              line('Placeholders it has to keep',
                  placeholders.map((Object? p) => '{$p}').join(', ')),
            const SizedBox(height: DVStudioStyle.space2),
            DVStudioTextInput(
              key: ValueKey<String>('dv-studio-translations-text-$locale/$key'),
              value: _draft,
              lines: 3,
              label: 'Text in $locale',
              semanticLabel: 'Text of $key in $locale',
              onChanged: (String v) => setState(() => _draft = v),
            ),
            const SizedBox(height: DVStudioStyle.space3),
            Wrap(
              spacing: DVStudioStyle.space2,
              runSpacing: DVStudioStyle.space2,
              children: <Widget>[
                DVStudioControl(
                  key: const ValueKey<String>('dv-studio-translations-save'),
                  label: _busy ? 'Saving…' : 'Save',
                  icon: Icons.check,
                  primary: true,
                  enabled: !_busy && _draft.isNotEmpty,
                  onTap: () => unawaited(_write('PUT', _path(<String>[locale, key]),
                      body: <String, Object?>{'text': _draft},
                      done: 'Saved. The app shows it now.')),
                ),
                if (entry['change'] != null)
                  DVStudioControl(
                    key: const ValueKey<String>('dv-studio-translations-remove'),
                    label: 'Use the built-in text',
                    icon: Icons.undo,
                    enabled: !_busy,
                    onTap: () {
                      _draftKey = null;
                      unawaited(_write('DELETE', _path(<String>[locale, key]),
                          done: 'Back to the built-in text.'));
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    ];
  }
}
