/// The text a page contains, taken from its source.
///
/// A Flutter web app has an empty body until JavaScript runs, so a crawler, a
/// link preview and a reader with scripting turned off all see nothing.
/// `dartvel prerender` can fix that, but it drives a real browser, and
/// `dartvel build web` does not run one — so pages shipped blank.
///
/// The generator already reads the page, and the text is in the source:
/// `DVText('...')` and `Text('...')` literals, in the order they are written.
/// That is not everything a rendered page says, and it is most of it, for the
/// cost of a regular expression rather than a browser.
library;

import 'dart:convert';

import 'document_fields.dart' show dvRevealNoscriptCss;
import 'find_in_page.dart';

/// Every string literal in the source.
///
/// Not "the first argument of DVText or Text": matching framework widget
/// names is hardcoding one level down, and real pages wrap their text in
/// their own components -- Heading, Body, Eyebrow, a code block holding a
/// list of strings. A generator that knows only the framework's names finds
/// nothing on them, which is what the site's own pages returned.
///
/// So: take every literal and decide by what it looks like, not by what
/// enclosed it.
final RegExp _literal = RegExp(r'''(?:'([^'\\\n]*)'|"([^"\\\n]*)")''');

/// Lines that are code rather than content.
///
/// An import or a library directive, whose URI is a string literal nobody
/// should read on the page. And an annotation: `@pragma('vm:entry-point')`
/// put "vm:entry-point" at the top of every page, and `@DVPage(title: ...)`
/// repeated the title inside the body it already titles.
final RegExp _directive =
    RegExp(r'^\s*(?:@|import\b|export\b|part\b|library\b)', multiLine: true);

/// Strings that are on the page as data rather than as prose.
bool _isProse(String value) {
  final text = value.trim();
  if (text.isEmpty) return false;
  // A route, an asset, a colour, a key: present in the source, meaningless in
  // a paragraph, and actively misleading in a search result.
  if (text.startsWith('/') || text.startsWith('#')) return false;
  if (RegExp(r'^[\w./-]+\.(png|jpg|svg|webp|json|dart|css|js)$')
      .hasMatch(text)) {
    return false;
  }
  // A single token with no spaces that looks like an identifier rather than a
  // word — snake_case, a path fragment, a hex value.
  if (!text.contains(' ') && RegExp(r'[_/\\]|^[0-9A-Fa-f]{6}$').hasMatch(text)) {
    return false;
  }
  return true;
}

/// The prose in [source], in order, without repeats.
///
/// Interpolated strings are skipped. `'Loaded at: $when'` in a body is worse
/// than nothing: it is visibly broken text on a page a crawler is reading.
List<String> dvPageText(String source) {
  final found = <String>[];
  final seen = <String>{};

  // Directive lines removed first: a package URI is a string literal and is
  // not something anyone should read on the page.
  final body = source
      .split('\n')
      .where((String line) => !_directive.hasMatch(line))
      .join('\n');

  for (final RegExpMatch match in _literal.allMatches(body)) {
    final value = (match.group(1) ?? match.group(2) ?? '').trim();
    if (value.contains(r'$')) continue;
    if (!_isProse(value)) continue;
    if (seen.add(value)) found.add(value);
  }
  return found;
}

/// The document's stylesheet: the page as a reader sees it before Flutter
/// has painted, and what is left of it once Flutter has.
///
/// Until the handover it is the page. Every page is a real, visible,
/// selectable, keyboard-navigable document from the first frame, so the block
/// is on the screen, drawn over the place Flutter will paint (above it, so a
/// first frame painted underneath shows nothing until the handover), in the
/// application's own theme: every colour, the typeface and the type scale are
/// custom properties the build reads from the running app and writes into the
/// shell (`document_theme.dart`). The fallbacks after each `var()` are what a
/// build with no browser to read the theme gets: a plain reading page.
///
/// When Flutter has drawn the route the document describes, the page shell
/// calls the handover ([dvDocumentHandoverScript]), which fades the block out
/// and puts `dv-app` on the root element. From then on it is the clipped box
/// one pixel square it used to be from the start: laid out, so the browser's
/// find searches it, painting nothing. A reader with scripting off never gets
/// there and keeps the document; a printer gets it from the `@media print`
/// rules, which also take away what Flutter paints into -- a canvas prints as
/// one bitmap the width of the window.
///
/// Every rule is scoped to `.dv-fallback`, or to the splash and the loading
/// bar the document replaces; none of it reaches the running application.
const String dvFallbackCss =
    // The page, on the screen, over the place Flutter paints.
    '.dv-fallback{box-sizing:border-box;position:relative;z-index:2147483000;'
    'min-height:100vh;margin:0;padding:0;'
    'background:var(--dv-bg,#fff);color:var(--dv-text,#111827);'
    'font-family:var(--dv-font,system-ui),-apple-system,BlinkMacSystemFont,'
    '"Segoe UI",Roboto,sans-serif;'
    'font-size:var(--dv-body-size,16px);line-height:var(--dv-body-height,1.6);'
    'font-weight:var(--dv-body-weight,400);'
    'letter-spacing:var(--dv-body-tracking,normal);'
    // Flutter turns selection and touch scrolling off on the body as it
    // boots; the document is still the page then.
    '-webkit-user-select:text;user-select:text;touch-action:auto;'
    'overflow-wrap:break-word;-webkit-text-size-adjust:100%}'
    '.dv-fallback:focus{outline:none}'
    '.dv-fallback *,.dv-fallback *::before,.dv-fallback *::after'
    '{box-sizing:border-box}'
    // A reading column, unless the build laid the page out as the
    // application draws it (`dv-frame`, from the capture's geometry).
    '.dv-fallback .dv-page{max-width:48rem;margin:0 auto;padding:24px 20px}'
    '.dv-fallback h1,.dv-fallback h2,.dv-fallback h3,.dv-fallback h4,'
    '.dv-fallback h5,.dv-fallback h6{margin:1.1em 0 .45em;color:inherit}'
    '.dv-fallback h1{font-size:var(--dv-h1-size,2rem);'
    'line-height:var(--dv-h1-height,1.2);font-weight:var(--dv-h1-weight,700);'
    'letter-spacing:var(--dv-h1-tracking,normal)}'
    '.dv-fallback h2{font-size:var(--dv-h2-size,1.5rem);'
    'line-height:var(--dv-h2-height,1.25);font-weight:var(--dv-h2-weight,700);'
    'letter-spacing:var(--dv-h2-tracking,normal)}'
    '.dv-fallback h3{font-size:var(--dv-h3-size,1.25rem);'
    'line-height:var(--dv-h3-height,1.3);font-weight:var(--dv-h3-weight,600);'
    'letter-spacing:var(--dv-h3-tracking,normal)}'
    '.dv-fallback h4,.dv-fallback h5,.dv-fallback h6'
    '{font-size:var(--dv-h4-size,1.05rem);line-height:var(--dv-h4-height,1.4);'
    'font-weight:var(--dv-h4-weight,600)}'
    '.dv-fallback p,.dv-fallback ul,.dv-fallback ol,.dv-fallback figure'
    '{margin:0 0 .75em}'
    '.dv-fallback ul,.dv-fallback ol{padding-left:1.4em}'
    '.dv-fallback a{color:var(--dv-primary,#2f6bff);text-decoration:none;'
    'border-radius:4px}'
    '.dv-fallback a:hover{text-decoration:underline}'
    // A link on a line of its own reads as one, with room to tap it.
    '.dv-fallback section>a{display:inline-block;padding:4px 0}'
    '.dv-fallback pre{overflow-x:auto;margin:0 0 1em;padding:16px;'
    'border-radius:8px;background:var(--dv-container,#f1f3f7);'
    'color:var(--dv-text,#111827)}'
    '.dv-fallback code{font-family:var(--dv-mono,ui-monospace),ui-monospace,'
    'Menlo,Consolas,monospace;font-size:.875em}'
    '.dv-fallback figure{padding:12px;border-radius:8px;'
    'background:var(--dv-container,#f1f3f7)}'
    '.dv-fallback video,.dv-fallback audio{max-width:100%}'
    // Forms: the theme's outlined field, its label above it.
    '.dv-fallback label{display:block;margin:0 0 4px;font-size:.875em;'
    'color:var(--dv-muted,inherit)}'
    '.dv-fallback input,.dv-fallback textarea{display:block;width:100%;'
    'min-height:48px;margin:0;padding:var(--dv-field-pad,12px 16px);'
    'font:inherit;color:inherit;background:var(--dv-field-bg,transparent);'
    'border:solid var(--dv-outline,#79747e);'
    'border-width:var(--dv-field-border,1px);'
    'border-radius:var(--dv-field-radius,4px)}'
    '.dv-fallback textarea{min-height:96px;resize:vertical}'
    // A control: the theme's button shape and type. Filled where the build
    // saw it filled, outlined otherwise.
    '.dv-fallback button{display:inline-flex;align-items:center;'
    'justify-content:center;gap:8px;min-height:40px;margin:0;padding:0 20px;'
    'font:inherit;font-size:var(--dv-button-size,14px);'
    'font-weight:var(--dv-button-weight,500);'
    'letter-spacing:var(--dv-button-tracking,normal);'
    'color:var(--dv-primary,#2f6bff);background:transparent;'
    'border:1px solid var(--dv-outline,#79747e);'
    'border-radius:var(--dv-button-radius,20px);cursor:pointer}'
    '.dv-fallback button.dv-filled{color:var(--dv-on-primary,#fff);'
    'background:var(--dv-primary,#2f6bff);border-color:transparent}'
    '.dv-fallback .dv-reveal{margin-top:4px}'
    // The keyboard's place, visible against the page at 3 to 1 or better
    // (the theme reader picks the colour, see dvDocumentFocusColor).
    '.dv-fallback :focus{outline:none}'
    '.dv-fallback :focus-visible{outline:2px solid var(--dv-focus,#2f6bff);'
    'outline-offset:2px}'
    '.dv-fallback .dv-skip{position:absolute;left:8px;top:8px;z-index:1;'
    'padding:8px 12px;background:var(--dv-bg,#fff);'
    'transform:translateY(-200%)}'
    '.dv-fallback .dv-skip:focus{transform:none}'
    // The page as the application lays it out, from the capture's geometry
    // (semantic_html.dart in dartvel_cli): rows of controls, and a side
    // column beside the content that folds away on a narrow screen.
    '.dv-fallback .dv-row{display:flex;flex-wrap:wrap;align-items:center;'
    'column-gap:16px;row-gap:4px}'
    'html:not(.dv-app) .dv-fallback .dv-row>section{display:contents}'
    '.dv-fallback .dv-row .dv-push{margin-left:auto}'
    '.dv-fallback .dv-cols{display:grid;'
    'grid-template-columns:minmax(0,var(--dv-side,16rem)) minmax(0,1fr);'
    'align-items:start}'
    '.dv-fallback .dv-cols.dv-side-end{'
    'grid-template-columns:minmax(0,1fr) minmax(0,var(--dv-side,16rem))}'
    // Laid out from the capture: the captured spacing is the spacing, so the
    // reading column's own margins go.
    '.dv-fallback .dv-frame :is(h1,h2,h3,h4,h5,h6,p,ul,ol,pre,figure)'
    '{margin:0}'
    '.dv-fallback .dv-frame section>a{padding:0}'
    '.dv-fallback .dv-side>summary{display:none}'
    '@media (max-width:840px){.dv-fallback .dv-cols{display:block}'
    '.dv-fallback .dv-side>summary{display:list-item;padding:8px 0;'
    'cursor:pointer;color:var(--dv-primary,#2f6bff)}}'
    // The browser's default 8px body margin, which Flutter's engine takes
    // away as it starts: gone from the first frame, so the document does not
    // move by it then. Only while the document is the page.
    'html:not(.dv-app) body{margin:0}'
    // What the document replaces. The splash covered a page that was already
    // here; the loading bar stays, thin, above it.
    '#dartvel-splash{display:none!important}'
    '#dartvel-progress{z-index:2147483647}'
    // Flutter's engine has made the body a fixed, unscrollable box: the
    // document scrolls itself, where it was.
    '.dv-pinned .dv-fallback{position:fixed;top:0;right:0;bottom:0;left:0;'
    'overflow:auto;overscroll-behavior:contain;-webkit-overflow-scrolling:touch}'
    // The handover: a fade, then the clipped box find and print read.
    '.dv-leaving .dv-fallback{opacity:0;transition:opacity .16s ease-out;'
    'pointer-events:none}'
    '@media (prefers-reduced-motion:reduce){'
    '.dv-leaving .dv-fallback{transition:none}}'
    '@media screen{.dv-app .dv-fallback{position:fixed;top:0;left:0;'
    'width:1px;height:1px;min-height:0;max-width:none;margin:0;padding:0;'
    'border:0;overflow:hidden;clip-path:inset(50%);white-space:normal;'
    'pointer-events:none;opacity:1;z-index:auto}}'
    // What the printer is given. Flutter's own host elements go first: they
    // are what the page looks like and not what it says.
    '@media print{'
    'flutter-view,flt-glass-pane,flt-scene-host,flt-semantics-host,canvas,'
    '#dartvel-progress{display:none!important}'
    '.dv-fallback{display:block!important;position:static!important;'
    'width:auto!important;height:auto!important;min-height:0!important;'
    'overflow:visible!important;clip-path:none!important;opacity:1!important;'
    'max-width:none;margin:0;padding:0;'
    'color:#000;background:#fff;font-size:11pt}'
    '.dv-fallback [data-dv-anchor]{display:block!important;'
    'content-visibility:visible!important}'
    '.dv-fallback .dv-cols{display:block!important}'
    '.dv-fallback .dv-js,.dv-fallback .dv-skip{display:none!important}'
    '.dv-fallback a{color:#000;text-decoration:underline}'
    // Nobody clicks a printed link, so it has to say where it went.
    '.dv-fallback a[href]::after{content:" (" attr(href) ")";font-size:.85em}'
    '.dv-fallback pre{background:#fff;color:#000;border:1px solid #999;'
    'white-space:pre-wrap}'
    '.dv-fallback h1,.dv-fallback h2,.dv-fallback h3{break-after:avoid}'
    '@page{margin:18mm}'
    '}';

/// What a reader whose browser will never run the app needs on top: the
/// controls that only work with script are not drawn, rather than drawn and
/// dead. Everything else is already on the screen.
const String dvFallbackNoscriptCss =
    '.dv-fallback .dv-js{display:none}'
    // A password's eye flips the field with script; with none it could only
    // be a button that does nothing.
    '$dvRevealNoscriptCss';

/// Both style elements the block is written with.
const String dvFallbackStyle =
    '<style class="dv-fallback-style">$dvFallbackCss</style>'
    '<noscript class="dv-fallback-style">'
    '<style>$dvFallbackNoscriptCss</style></noscript>';

/// The handover, inline after the block so it runs before anything else has
/// loaded, and with no dependency on the application's script.
///
/// It does two things before Flutter is ready. When the engine makes the
/// body a fixed, unscrollable box -- which it does as it starts, a second or
/// more before it paints -- the document becomes its own scroller at the
/// position the reader had (`dv-pinned`), so the page does not jump to the
/// top under them. And a press on a control that needs the application
/// (`button.dv-js`) is remembered, so it can be pressed again once the
/// application is there.
///
/// `window.__dvHandover(callback)` is the handover itself, called by the page
/// shell (`document_handover_web.dart` in dartvel_flutter) once Flutter has
/// drawn the route. It gives [callback] what the application needs to carry
/// on where the reader is -- the paragraph at the top of the screen and how
/// far down it sat, the focused control, what was typed into each field, a
/// press waiting -- as JSON, then fades the block out and clips it. A reader
/// in the middle of selecting text is not interrupted: the handover waits
/// until the selection is let go, or eight seconds. Typed values are emptied
/// from the document once handed over, so no password is left in the page.
///
/// If no page shell ever calls it -- an application route with no shell, a
/// build that fails on the client -- it happens by itself ten seconds after
/// the first frame, so the application is never left underneath.
const String dvDocumentHandoverScript = '(function(){'
    'var d=document,h=d.documentElement,'
    'f=d.querySelector(".dv-fallback:not([data-dv-runtime])");'
    'if(!f||h.classList.contains("dv-app"))return;'
    'var b=d.body,pinned=false,done=false,pending=null,mo=null,'
    // Where the window was scrolled, kept as it scrolls: once the engine has
    // fixed the body the window is already back at the top.
    'last=window.scrollY||0;'
    'addEventListener("scroll",function(){if(!pinned)last=window.scrollY||0},'
    '{passive:true});'
    'f.setAttribute("tabindex","-1");'
    // A side column the application folds away on a phone starts folded
    // there, before the first paint; it is open in the HTML for a reader
    // with scripting off.
    'var mq=window.matchMedia&&matchMedia("(max-width:840px)");'
    'function fold(){var s=f.querySelectorAll("details.dv-side");'
    'for(var i=0;i<s.length;i++)s[i].open=!(mq&&mq.matches)}'
    'fold();if(mq&&mq.addEventListener)mq.addEventListener("change",fold);'
    'function pin(){'
    'if(pinned||done||!b)return;'
    'var s=getComputedStyle(b);'
    'if(s.position!=="fixed"&&s.overflowY!=="hidden")return;'
    'pinned=true;'
    'var y=Math.max(last,window.scrollY||0);'
    'h.classList.add("dv-pinned");'
    'f.scrollTop=y;'
    'var a=d.activeElement;'
    'if(!a||a===b||a===h)f.focus({preventScroll:true})}'
    // Flutter's view is inert while the document is the page: nothing in
    // it can take the focus from a reader typing into the document, Tab does
    // not wander into a page nobody can see, and a screen reader reads the
    // page once.
    'function still(){var v=d.querySelectorAll("flutter-view,flt-glass-pane");'
    'for(var i=0;i<v.length;i++)if(!done)v[i].setAttribute("inert","")}'
    'function watch(){pin();still()}'
    'if(window.MutationObserver&&b){mo=new MutationObserver(watch);'
    'mo.observe(b,{attributes:true,attributeFilter:["style","class"],'
    'childList:true})}'
    'watch();'
    'f.addEventListener("click",function(e){'
    'var t=e.target&&e.target.closest&&e.target.closest("button.dv-js");'
    'if(t)pending=t.getAttribute("aria-label")||t.textContent},true);'
    'function anchor(){'
    'var top=pinned?f.scrollTop:(window.scrollY||0);'
    'if(top<2)return null;'
    'var edge=pinned?f.getBoundingClientRect().top:0,'
    'view=pinned?f.clientHeight:innerHeight,'
    'all=f.querySelectorAll("[data-dv-anchor]");'
    'for(var i=0;i<all.length;i++){'
    'var e=all[i].firstElementChild||all[i],q=e.getBoundingClientRect();'
    'if(q.height>0&&q.bottom>edge+1)return{text:(e.textContent||"").trim()'
    '.slice(0,500),offset:Math.round(q.top-edge),view:Math.round(view)}}'
    'return null}'
    'function focused(){'
    'var a=d.activeElement;'
    'if(!a||a===f||!f.contains(a))return null;'
    'var o={tag:a.tagName.toLowerCase(),'
    'label:a.getAttribute("data-dv-field")||a.getAttribute("aria-label")||'
    '(a.textContent||"").trim().slice(0,200),href:a.getAttribute("href")};'
    'if(a.hasAttribute("data-dv-field")){'
    'try{o.start=a.selectionStart;o.end=a.selectionEnd}catch(x){}}'
    'return o}'
    'function fields(){'
    'var out=[],all=f.querySelectorAll("[data-dv-field]");'
    'for(var i=0;i<all.length;i++){var e=all[i];'
    'if(e.value)out.push({label:e.getAttribute("data-dv-field"),'
    'value:e.value,password:e.type==="password"})}'
    'return out}'
    'function selecting(){'
    'var s=window.getSelection&&getSelection();'
    'return!!(s&&!s.isCollapsed&&s.anchorNode&&f.contains(s.anchorNode))}'
    'function go(callback){'
    'if(done)return;done=true;'
    'var state={anchor:anchor(),focus:focused(),fields:fields(),'
    'pending:pending};'
    'var all=f.querySelectorAll("[data-dv-field]");'
    'for(var i=0;i<all.length;i++)all[i].value="";'
    'var calm=window.matchMedia&&'
    'matchMedia("(prefers-reduced-motion: reduce)").matches;'
    'if(mo)mo.disconnect();'
    'var v=d.querySelectorAll("[inert]");'
    'for(var k=0;k<v.length;k++)if(!f.contains(v[k]))v[k].removeAttribute("inert");'
    'h.classList.add("dv-leaving");'
    'setTimeout(function(){'
    'h.classList.add("dv-app");'
    'h.classList.remove("dv-leaving");h.classList.remove("dv-pinned");'
    'f.setAttribute("aria-hidden","true");f.removeAttribute("tabindex");'
    'var s=f.querySelectorAll("[data-dv-anchor]");'
    'for(var j=0;j<s.length;j++)s[j].setAttribute("hidden","until-found")'
    '},calm?0:170);'
    'if(callback)try{callback(JSON.stringify(state))}catch(x){}}'
    'window.__dvHandover=function(callback){'
    'if(done)return false;'
    'if(!selecting()){go(callback);return true}'
    'var t=setTimeout(function(){go(callback)},8000);'
    'd.addEventListener("selectionchange",function w(){'
    'if(selecting())return;'
    'd.removeEventListener("selectionchange",w);clearTimeout(t);go(callback)});'
    'return true};'
    'addEventListener("flutter-first-frame",function(){'
    'setTimeout(function(){if(!done)window.__dvHandover()},10000)},{once:true})'
    '})()';

/// Whether the block a page was served with is no longer the page on screen.
///
/// The application routes on the client, so one navigation later the block in
/// the document describes the page the reader arrived on. Printing that is a
/// worse answer than printing nothing, and it is the kind that looks right:
/// the right title in the tab, somebody else's page on the paper. [stamped]
/// is what the build wrote on the block, [current] is where the reader is.
///
/// Nothing stamped means nothing to compare, and a block dropped on a guess
/// is a page that stops printing for no reason.
bool dvFallbackIsStale(String? stamped, String current) {
  if (stamped == null || stamped.isEmpty) return false;
  String trim(String path) {
    final String trimmed = path.replaceAll(RegExp(r'/+$'), '');
    return trimmed.isEmpty ? '/' : trimmed;
  }

  return trim(stamped) != trim(current);
}

/// The block's opening tag, carrying the path it was written for.
String _openFallback(String? path) {
  if (path == null || path.isEmpty) return '<div class="dv-fallback">';
  const escape = HtmlEscape(HtmlEscapeMode.attribute);
  return '<div class="dv-fallback" data-dv-path="${escape.convert(path)}">';
}

/// Markers, so a rebuild replaces the block rather than adding another.
const String _open = '<!-- dartvel:text -->';
const String _close = '<!-- /dartvel:text -->';

/// Put [lines] into [html] as the page's own document.
///
/// In the document rather than inside `<noscript>`: a browser that is running
/// the app does not parse noscript content into the page at all, so nothing
/// there can be styled, read by a screen reader or printed. It is the page on
/// the screen until Flutter takes over ([dvDocumentHandoverScript]), the page
/// for good for a reader with scripting off, and the page a printer gets --
/// the only copy worth printing, since the app itself is a canvas.
String dvApplyPageText(String html, List<String> lines, {String? path}) {
  final cleaned =
      html.replaceAll(RegExp('$_open.*?$_close\n?', dotAll: true), '');
  if (lines.isEmpty) return cleaned;

  final at = cleaned.indexOf('</body>');
  // No body to put it in. Unchanged beats inventing structure around
  // someone's template.
  if (at < 0) return cleaned;

  const escape = HtmlEscape(HtmlEscapeMode.element);
  // The first line is the page's own heading; a document with no h1 reads as
  // a fragment to a crawler.
  final StringBuffer content = StringBuffer()
    ..writeln('<h1>${escape.convert(lines.first)}</h1>');
  for (final String line in lines.skip(1)) {
    content.writeln('<p>${escape.convert(line)}</p>');
  }
  return '${cleaned.substring(0, at)}${_block(content.toString(), path)}'
      '${cleaned.substring(at)}';
}

/// Put ready-made semantic HTML into the crawler-visible region.
///
/// [dvApplyPageText] escapes what it is given, because it is given plain
/// strings pulled out of the page source. The semantics tree produces markup
/// — headings, anchors, landmarks — and passing that through the same path
/// would ship `&lt;h2&gt;` on every page, which is worse than the paragraphs
/// it replaces.
///
/// Both write into the same marked region, so calling this after the text
/// extractor replaces its output rather than appending to it.
String dvApplyPageHtml(String html, String content, {String? path}) {
  final cleaned =
      html.replaceAll(RegExp('$_open.*?$_close\n?', dotAll: true), '');
  if (content.trim().isEmpty) return cleaned;

  final at = cleaned.indexOf('</body>');
  // No body to put it in. Unchanged beats inventing structure around
  // someone's template.
  if (at < 0) return cleaned;

  return '${cleaned.substring(0, at)}${_block(content.trim(), path)}'
      '${cleaned.substring(at)}';
}

/// The marked region: the stylesheet, the document, and the handover.
///
/// The content goes in a reading column (`dv-page`) unless it brings its own
/// layout (`dv-frame`, written by the build from the capture's geometry).
String _block(String content, String? path) {
  final String findable = dvFindableHtml(content);
  final bool framed = content.startsWith('<div class="dv-frame"') ||
      content.startsWith('<style') && content.contains('<div class="dv-frame"');
  final StringBuffer out = StringBuffer()
    ..writeln(_open)
    ..writeln(dvFallbackStyle)
    ..writeln(_openFallback(path))
    ..writeln(framed ? findable : '<div class="dv-page">\n$findable\n</div>')
    ..writeln('</div>')
    ..writeln('<script>$dvDocumentHandoverScript</script>')
    ..writeln(_close);
  return out.toString();
}
