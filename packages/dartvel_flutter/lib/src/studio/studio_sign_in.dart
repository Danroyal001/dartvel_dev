/// Studio's sign-in: a page of the Studio app, at `<mount>/login`.
///
/// Studio signs people in itself rather than sending them to the
/// application's `/login`, which an application can turn off, move or
/// replace, and whose router does not know the mount exists. It signs in
/// against the application's own accounts, through the auth endpoints the
/// mount answers at `<mount>/api/auth/*`, asks for the second factor when
/// the account has one, and then asks the mount whether this person may open
/// Studio at all. Studio itself is loaded from the server, which decides on
/// the Studio.access grant; nothing here grants anything.
library;

import 'package:material_ui/material_ui.dart';

import '../../dartvel_flutter.dart';
import '../widgets/form_spam_guard.dart' show DVFormSpamGuard;
import '../widgets/password_reveal.dart';

/// Where, inside [mount], a person signing in is sent afterwards.
///
/// Only a path inside the mount, or inside one of [also] -- the other mounts
/// Studio's grant guards and sends here to sign in, such as a documentation
/// site with `access: studio` -- and never the sign-in itself. Anything else
/// -- another site, a protocol-relative `//host`, a page of the application
/// -- is Studio's front page: a sign-in that could be pointed anywhere is a
/// link somebody can send a person to.
String dvStudioSignInTarget(String mount, String? from,
    {List<String> also = const <String>[]}) {
  final String home = '$mount/';
  final String value = from ?? '';
  if (value.contains('//') || value.contains('\\')) return home;
  bool under(String base) => value == base || value.startsWith('$base/');
  final bool inside = under(mount) || also.any(under);
  final bool login =
      value == '$mount/login' || value.startsWith('$mount/login?');
  return inside && !login ? value : home;
}

/// Studio's frame, inheriting the application's effective theme around [home].
///
/// Shared by Studio's screens and its sign-in, which are separate deferred
/// libraries, so both look the same without either reaching the other.
///
/// Inside an application -- Studio's routes are the application's -- it is a
/// navigator of its own under the application's router, which never reports
/// a route to the browser: the address stays the Studio route it was opened
/// at. A `MaterialApp` here told the browser it was at `/`, so a reload opened
/// the site instead of Studio. On its own, with nothing around it, it is the
/// whole application.
class DVStudioFrame extends StatefulWidget {
  const DVStudioFrame({super.key, required this.title, required this.home});

  final String title;
  final Widget home;

  @override
  State<DVStudioFrame> createState() => _DVStudioFrameState();
}

class _DVStudioFrameState extends State<DVStudioFrame> {
  // Studio's own: the application's belongs to the application's navigator,
  // and one controller shared by two navigators is an error.
  final HeroController _heroes = MaterialApp.createMaterialHeroController();

  @override
  void dispose() {
    _heroes.dispose();
    super.dispose();
  }

  /// Follow the effective app theme, including an explicit theme mode.
  static Widget _keyed(BuildContext context, Widget child) {
    final theme = Theme.of(context);
    DVStudioStyle.bindTheme(theme);
    // Keyed by the colours, not by the ThemeData: a ThemeData rebuilt with the
    // same colours is often not == (its fresh component themes), and a new
    // key throws away every screen's state below it -- the records ticked in
    // a list were let go the moment a confirmation dialog opened over it.
    return KeyedSubtree(
      key: ValueKey<(Brightness, ColorScheme)>((theme.brightness, theme.colorScheme)),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (Navigator.maybeOf(context) == null) {
      return MaterialApp(
        title: widget.title,
        debugShowCheckedModeBanner: false,
        theme: dartvelDefaultTheme(.light),
        darkTheme: dartvelDefaultTheme(.dark),
        builder: (BuildContext context, Widget? child) =>
            _keyed(context, child ?? const SizedBox.shrink()),
        home: widget.home,
      );
    }
    Widget frame = Title(
      title: widget.title,
      color: Theme.of(context).colorScheme.primary,
      child: ScaffoldMessenger(
        child: HeroControllerScope(
          controller: _heroes,
          child: Navigator(
            // Not the application's route: the browser's address is the
            // application router's to keep.
            reportsRouteUpdateToEngine: false,
            onGenerateRoute: (RouteSettings settings) =>
                MaterialPageRoute<void>(
                  settings: settings,
                  builder: (BuildContext context) =>
                      _keyed(context, widget.home),
                ),
          ),
        ),
      ),
    );
    // An application with no Material localizations of its own still gets
    // Studio's dialogs and fields labelled.
    if (Localizations.of<MaterialLocalizations>(
          context,
          MaterialLocalizations,
        ) ==
        null) {
      frame = Localizations(
        locale: const Locale('en', 'US'),
        delegates: const <LocalizationsDelegate<Object?>>[
          DefaultMaterialLocalizations.delegate,
          DefaultWidgetsLocalizations.delegate,
        ],
        child: frame,
      );
    }
    return frame;
  }
}

/// The sign-in page.
class DVStudioSignInScreen extends StatefulWidget {
  const DVStudioSignInScreen({
    super.key,
    required this.client,
    required this.mount,
    this.from,
    this.title = 'Studio',
    required this.open,
    this.returns = const <String>[],
  });

  /// The other mounts a person signing in may be sent back to.
  final List<String> returns;

  final DVStudioClient client;

  /// The admin mount, with no trailing slash: `/__studio`.
  final String mount;

  /// Where the person was going when they were sent here.
  final String? from;

  final String title;

  /// Loads [path] from the server, as a page.
  final void Function(String path) open;

  @override
  State<DVStudioSignInScreen> createState() => _DVStudioSignInScreenState();
}

class _DVStudioSignInScreenState extends State<DVStudioSignInScreen> {
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _code = TextEditingController();
  bool _askingForCode = false;

  /// The form's spam protection, as the application's own sign-in has it:
  /// the stamp the server signs when the form is drawn, the honeypot of the
  /// server-rendered page, and the captcha when the project names one.
  final DVFormSpamGuard _spam = DVFormSpamGuard(action: 'sign-in');

  @override
  void initState() {
    super.initState();
    // What was typed into the server-rendered form before the app painted.
    dvTakeOverServerField('Email', _email);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _spam.start(context);
  }

  bool _busy = false;
  String? _problem;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _code.dispose();
    _spam.dispose();
    super.dispose();
  }

  Future<DVStudioReply> _post(String path, Map<String, Object?> body) =>
      widget.client.transport('POST', path, body: body);

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      if (!_askingForCode) {
        final DVStudioReply reply = await _spam.submit(() => _post(
            'api/auth/sign-in',
            <String, Object?>{'email': _email.text.trim(), 'password': _password.text}));
        if (reply.status == 422) {
          return _say(const DVFormRefused().message);
        }
        if (reply.status == 429) {
          return _say('Too many attempts. Wait a minute and try again.');
        }
        if (reply.status != 200) {
          return _say('That email and password do not match an account.');
        }
        final Object? body = reply.body;
        if (body is Map && body['mfaRequired'] == true) {
          setState(() => _askingForCode = true);
          return;
        }
      } else {
        final String value = _code.text.trim();
        final bool digits = RegExp(r'^[0-9 ]+$').hasMatch(value);
        final DVStudioReply reply = await _post(
            'api/auth/second-factor',
            digits
                ? <String, Object?>{'code': value.replaceAll(' ', '')}
                : <String, Object?>{'recoveryCode': value});
        if (reply.status != 200) {
          return _say('That code did not match. Try the next one.');
        }
      }
      final DVStudioReply access =
          await widget.client.transport('GET', 'api/access');
      final Object? body = access.body;
      if (access.status != 200 || body is! Map || body['granted'] != true) {
        return _say('This account may not open Studio.');
      }
      widget.open(dvStudioSignInTarget(widget.mount, widget.from,
          also: widget.returns));
    } on DVFormRefused catch (refused) {
      _say(refused.message);
    } on Object {
      _say('Could not reach the server. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _say(String problem) {
    if (mounted) setState(() => _problem = problem);
  }

  Widget _field(
    String label,
    TextEditingController controller, {
    required String key,
    bool secret = false,
    bool autofocus = false,
    Iterable<String>? autofill,
  }) {
    // A hidden field gets the eye every password field in Dartvel has.
    Widget input(bool obscured, Widget? eye) {
      return TextField(
        key: ValueKey<String>(key),
        controller: controller,
        obscureText: obscured,
        autofocus: autofocus,
        autofillHints: autofill,
        enabled: !_busy,
        onSubmitted: (_) => _submit(),
        style: const TextStyle(fontSize: 14, color: DVStudioStyle.ink),
        decoration: InputDecoration(
          suffixIcon: eye,
          labelText: label,
          isDense: true,
          filled: true,
          fillColor: DVStudioStyle.canvas,
          contentPadding: const .symmetric(horizontal: 12, vertical: 12),
          border: OutlineInputBorder(
            borderRadius: .circular(DVStudioStyle.radius),
            borderSide: const BorderSide(color: DVStudioStyle.lineStrong),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: .circular(DVStudioStyle.radius),
            borderSide: const BorderSide(color: DVStudioStyle.lineStrong),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: .circular(DVStudioStyle.radius),
            borderSide:
                const BorderSide(color: DVStudioStyle.accent, width: 1.5),
          ),
        ),
      );
    }

    return DVBox.list(
      <Widget>[
        DVStudioStyle.caption(label, color: DVStudioStyle.ink),
        if (secret)
          DVPasswordRevealBuilder(
            label: label,
            controller: controller,
            eyeColor: DVStudioStyle.faint,
            builder: (BuildContext context, bool obscured, Widget eye) =>
                input(obscured, eye),
          )
        else
          input(false, null),
      ],
      spacing: 6,
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget form = DVBox.list(
      <Widget>[
        const SizedBox(
          width: 36,
          height: 36,
          child: CustomPaint(painter: DVStudioMarkPainter()),
        ),
        DVBox.list(
          <Widget>[
            DVStudioStyle.title('Sign in to Studio'),
            DVStudioStyle.caption(_askingForCode
                ? 'Enter the code from your authenticator app, or a recovery '
                    'code.'
                : widget.title),
          ],
          spacing: 4,
        ),
        if (!_askingForCode) ...<Widget>[
          _field('Email', _email,
              key: 'dv-studio-sign-in-email',
              autofocus: true,
              autofill: const <String>[AutofillHints.username, AutofillHints.email]),
          _field('Password', _password,
              key: 'dv-studio-sign-in-password',
              secret: true,
              autofill: const <String>[AutofillHints.password]),
        ] else
          _field('Code', _code,
              key: 'dv-studio-sign-in-code',
              autofocus: true,
              autofill: const <String>[AutofillHints.oneTimeCode]),
        if (!_askingForCode) _spam.challenge(),
        if (_problem != null)
          DVStudioStyle.banner(
            tone: DVStudioStyle.danger,
            icon: Icons.error_outline,
            child: Text(_problem!,
                style: DVStudioStyle.bannerText(DVStudioStyle.danger)),
          ),
        DVStudioControl(
          key: const ValueKey<String>('dv-studio-sign-in-submit'),
          label: _busy
              ? 'Signing in…'
              : _askingForCode ? 'Continue' : 'Sign in',
          enabled: !_busy,
          primary: true,
          onTap: _submit,
        ),
      ],
      spacing: DVStudioStyle.space5,
    );

    return Material(
      color: DVStudioStyle.canvas,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const .all(DVStudioStyle.space4),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Container(
                padding: const .all(DVStudioStyle.space8 - 4),
                decoration: BoxDecoration(
                  color: DVStudioStyle.surface,
                  border: Border.all(color: DVStudioStyle.line),
                  borderRadius: .circular(DVStudioStyle.radiusLarge),
                ),
                child: AutofillGroup(child: form),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
