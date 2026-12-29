/// A form field in a server-rendered document: a labelled input a person can
/// type into before the application's script has run, and -- for a password
/// -- the eye that shows what they typed.
///
/// One writer for every document the server sends: the pages the build
/// captured (`dvSemanticHtml` in dartvel_cli) and Studio's own sign-in and
/// setup, which no capture can reach. The words and the markup are the
/// running app's own: the eye is "Show password", that name is its tooltip,
/// and `aria-pressed` says whether the password is showing, as the eye
/// Flutter draws once it has taken over (`DVPasswordReveal` in
/// dartvel_flutter) says it.
///
/// `data-dv-field` carries the field's label, which is how the running app
/// finds the input it replaces and takes over what was typed into it.
library;

import 'dart:convert';

const HtmlEscape _text = HtmlEscape(HtmlEscapeMode.element);
const HtmlEscape _attribute = HtmlEscape(HtmlEscapeMode.attribute);

/// The eye's name, tooltip and `aria-label`.
const String dvRevealName = 'Show password';

/// What pressing the document's eye does: flips the field it controls (its
/// `aria-controls`) between hidden and shown, and says which in
/// `aria-pressed`, so the button works before the application's own script
/// has loaded.
///
/// A script element, never an inline `onclick`: a Dartvel page's
/// Content-Security-Policy lists its inline scripts by hash
/// (`'inline-scripts'`, see `dvPageContentSecurityPolicy`) and never writes
/// `'unsafe-inline'`, and no hash allows an inline event handler -- the eye
/// was dead under every app's policy until Flutter took over (Dartvel
/// Authenticator's sign-in, 3.50.12). Every eye carries this same text, so
/// one hash allows them all; it listens once for the whole document and finds
/// the eye by its `data-dv-reveal` attribute. It has no `<` or `>`, so a
/// reader of the document's markup never mistakes it for a tag.
///
/// A browser with scripting off cannot change an input's type at all, so
/// there the eye is not drawn ([dvRevealNoscriptCss]) rather than drawn and
/// dead.
const String dvRevealScript = '(function(d){if(d.__dvReveal)return;d.__dvReveal=1;'
    'd.addEventListener("click",function(e){'
    'var b=e.target&&e.target.closest&&e.target.closest("[data-dv-reveal]");'
    'if(!b)return;var f=d.getElementById(b.getAttribute("aria-controls"));'
    'if(!f)return;var s=f.type=="password";f.type=s?"text":"password";'
    'b.setAttribute("aria-pressed",s)})})(document)';

/// What a texted code's field does in the server-rendered page: asks the
/// browser for the code in the text message (WebOTP,
/// `navigator.credentials.get({otp: {transport: ['sms']}})`) as soon as the
/// field is in the page, and types it into the field as a person would --
/// its value, then an `input` event -- so the handover carries it into the
/// app's own field (`DVSsrField` in dartvel_flutter) and the app submits it.
///
/// Only where the browser has WebOTP (`'OTPCredential' in window`: Chrome
/// and Edge on Android); everywhere else it does nothing, and iOS Safari
/// fills the same field from `autocomplete="one-time-code"` itself. One
/// request per page, kept on `window.__dvWebOtp` -- its promise (`p`), its
/// AbortController (`a`) and the code once it came (`c`) -- which the app
/// takes over at the handover instead of asking a second time (a second
/// request would cancel the first). Cancelled when the visitor leaves the
/// page; the app cancels it when its field goes.
///
/// A script element whose text never changes, for the reason
/// [dvRevealScript] is: the page policy lists it by one hash. It evaluates
/// nothing and has no `<` or `>`.
const String dvWebOtpScript = '(function(w,d){if(!("OTPCredential" in w)||w.__dvWebOtp)return;'
    'var c=new AbortController(),o={a:c,c:null};w.__dvWebOtp=o;'
    'w.addEventListener("pagehide",function(){c.abort()});'
    'try{o.p=navigator.credentials.get({otp:{transport:["sms"]},signal:c.signal})'
    '.then(function(r){var k=r&&r.code;if(!k)return null;o.c=k;'
    'var f=d.querySelector("input[data-dv-sms-code]:not([data-dv-taken])");'
    'if(f&&!d.documentElement.hasAttribute("data-dv-app")){f.value=k;'
    'f.dispatchEvent(new Event("input",{bubbles:true}));'
    'f.dispatchEvent(new Event("change",{bubbles:true}))}return k},'
    'function(){return null})}catch(e){o.p=Promise.resolve(null)}})(window,document)';

/// Hides the eye from a reader with scripting off.
const String dvRevealNoscriptCss = '.dv-fallback .dv-reveal{display:none}';

/// The `inputmode` values that choose a keyboard. `text` is the default and
/// `none` hides the keyboard, so neither is a kind of field.
const Set<String> dvInputModes = <String>{
  'tel',
  'numeric',
  'decimal',
  'email',
  'url',
  'search',
};

/// One field, as a paragraph holding its label and its input.
///
/// [type] is an `<input>` type (`text`, `email`, `password`, ...) or
/// `textarea`; anything that is not a plain word is written as `text`, since
/// it goes into an attribute. [id] must be unique in the document.
/// [autocomplete] is the token a password manager matches on; a password
/// field defaults to `current-password`. [inputMode] is the `inputmode` hint
/// that picks a phone's keyboard (`tel`, `numeric`, `decimal`, `email`,
/// `url`); anything that is not one of those words is not written.
///
/// [smsCode] marks the field for a code sent by text message
/// (`DVInputKind.smsCode` and `DV.Auth.askForCode(sentBy: .sms)` in
/// dartvel_flutter): it is a `one-time-code` input with the digit keyboard,
/// and it carries [dvWebOtpScript], which reads the code from the message
/// where the browser can.
String dvDocumentField({
  required String type,
  required String label,
  required String id,
  String? autocomplete,
  String? inputMode,
  bool smsCode = false,
}) {
  final String name = _attribute.convert(label);
  final StringBuffer out = StringBuffer(
      '<p><label for="$id">${_text.convert(label)}</label> ');
  if (type == 'textarea') {
    out.write('<textarea id="$id" name="$name" data-dv-field="$name">'
        '</textarea></p>');
    return out.toString();
  }
  final String safeType = RegExp(r'^[a-z-]+$').hasMatch(type) ? type : 'text';
  final String? complete = smsCode
      ? 'one-time-code'
      : autocomplete ?? (safeType == 'password' ? 'current-password' : null);
  final String? mode = smsCode ? 'numeric' : inputMode;
  out.write('<input id="$id" type="$safeType" name="$name" '
      'data-dv-field="$name"');
  if (complete != null) {
    out.write(' autocomplete="${_attribute.convert(complete)}"');
  }
  if (mode != null && dvInputModes.contains(mode)) {
    out.write(' inputmode="$mode"');
  }
  if (smsCode) out.write(' data-dv-sms-code');
  out.write('>');
  if (smsCode) out.write('<script>$dvWebOtpScript</script>');
  if (safeType == 'password') {
    final String eye = _attribute.convert(dvRevealName);
    out.write('<button type="button" class="dv-reveal" aria-controls="$id" '
        'aria-pressed="false" title="$eye" aria-label="$eye" data-dv-reveal>'
        '${_text.convert(dvRevealName)}</button><script>$dvRevealScript</script>');
  }
  out.write('</p>');
  return out.toString();
}

/// The honeypot's label, in the document and in the app: what a person
/// would read if they ever met it, and how the app finds it to carry over
/// what a bot typed into the document (see `form_protection.dart`).
const String dvTrapLabel = 'Leave this field empty';

/// The rule that keeps the honeypot off the screen: moved out of view rather
/// than `display:none`, which a form-filling bot knows to skip.
const String dvTrapCss =
    '.dv-fallback .dv-trap{position:absolute;left:-10000px;top:auto;'
    'width:1px;height:1px;overflow:hidden}';

/// The honeypot of a server-rendered form: a field no person sees, reaches
/// with Tab, hears from a screen reader or has filled by a password manager,
/// which a form-filling bot fills like every other. Written once per document
/// that has fields.
String dvDocumentTrap({String id = 'dv-trap'}) =>
    '<p class="dv-trap" aria-hidden="true"><label for="$id">$dvTrapLabel</label> '
    '<input id="$id" type="text" name="dv-trap" data-dv-field="$dvTrapLabel" '
    'tabindex="-1" autocomplete="off" spellcheck="false"></p>';
