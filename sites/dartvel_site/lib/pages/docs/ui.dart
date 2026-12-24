import 'package:material_ui/material_ui.dart';

import '../../components/fold_demo.dart';
import '../../dartvel_client/dartvel_client.dart';

@DVPage(
  title: 'Dartvel UI: DVBox, DVText, modifiers and layouts',
  description:
      'Build screens from two widgets, DVBox for layout and DVText '
      'for text, and style both with a chain of modifiers on the widget.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsUiPage(BuildContext context) => const DocsArticle(
  page: DVRoutes.docsui,
  lead: <String>[
    'Build screens from two widgets: DVBox for layout and DVText for text.',
    'Style both with one chain of modifiers.',
  ],
  sections: <DocsSection>[
    DocsSection(
      id: 'text',
      title: 'Show text with DVText',
      children: <Widget>[
        DocsCode('ui-text'),
        DocsText('Chain modifiers on the text to size, weight and colour it.'),
        DocsCode('ui-text-style'),
        Bullets(<String>[
          'semanticHeading(1) marks the text as a heading for screen '
              'readers and search engines.',
          'maxLines(2) cuts long text with an ellipsis.',
        ]),
        DocsNote(
          'Ctrl+F finds text on the web',
          'Flutter draws text on a canvas, so each page also keeps a '
              'hidden copy of its text for the browser\'s find bar. A match '
              'scrolls the page to that paragraph. Static web hosting '
              'explains how, and which browsers support it.',
        ),
      ],
    ),
    DocsSection(
      id: 'box',
      title: 'Wrap one child with DVBox',
      children: <Widget>[
        DocsText(
          'DVBox(child) and a chain of modifiers give a single child '
          'padding, a background, a border and corners.',
        ),
        DocsCode('ui-box'),
        DocsNote(
          'One child only',
          'DVBox(widget) takes one child. For several, use the layout '
              'constructors below.',
        ),
      ],
    ),
    DocsSection(
      id: 'layouts',
      title: 'Lay out children in a list, row, grid or wrap',
      children: <Widget>[
        DocsCode('ui-layouts'),
        DocsTable(
          columns: <String>['Constructor', 'Lays out'],
          rows: <List<String>>[
            <String>['DVBox.list', 'A vertical column'],
            <String>['DVBox.row', 'A row that stacks when it does not fit'],
            <String>['DVBox.wrapLine', 'A row that wraps onto new lines'],
            <String>['DVBox.grid', 'Columns that step down on narrow screens; crossAlign: stretch makes the cards of a row one height'],
            <String>['DVBox.masonry', 'A grid of uneven heights'],
            <String>['DVBox.stack', 'Children on top of each other'],
            <String>[
              'DVBox.scrollableList',
              'A column that scrolls, building only the rows on screen',
            ],
            <String>['DVBox.horizontalScrollable', 'A row that scrolls'],
            <String>['DVBox.twoPane', 'Two panes, one each side of a fold'],
            <String>[
              'DVBox.threePane',
              'Three panes, one per panel of a tri-fold',
            ],
          ],
        ),
        Bullets(<String>[
          'list, row and wrapLine take spacing (8 by default), align and '
              'crossAlign.',
          'A list that scrolls builds only the rows near the screen, so a '
              'page of hundreds of rows loads as fast as one screen of them. '
              'You write nothing for it: no ListView.builder. Ctrl+F still '
              'finds every row, and the page HTML still has every row.',
          'scrollableList takes itemExtentBuilder: the height of each row, by '
              'row index. Scrolling far or jumping to a row then needs no '
              'measuring. The gaps are spacing tall and are not asked about.',
          'align is DVAlign: start, center, end, spaceBetween, spaceAround '
              'or spaceEvenly.',
          'crossAlign is DVCrossAlign: stretch (the default), start, '
              'center or end.',
        ]),
      ],
    ),
    DocsSection(
      id: 'modifiers',
      title: 'Style anything with a chain of modifiers',
      children: <Widget>[
        DocsText(
          'Chain modifiers on DVBox, DVText, DVChoice and DVSwitch. Each '
          'call returns a new widget with one more step, applied on top of '
          'what it already had.',
        ),
        DocsText(
          'A style you use in more than one place is a DVModifier value. '
          '.modifier(shared) layers it on, and the chain goes on after it.',
        ),
        DocsCode('ui-shared-style'),
        DocsTable(
          columns: <String>['Group', 'Methods'],
          rows: <List<String>>[
            <String>[
              'Spacing and size',
              'padding, paddingSymmetric, '
                  'paddingOnly, margin, width, height, maxWidth, minWidth, '
                  'maxHeight, minHeight, align, centered, fill',
            ],
            <String>[
              'Surface',
              'backgroundColor, gradient, backgroundImage, '
                  'border, rounded, radius, shadow, card, clipContent',
            ],
            <String>['Effects', 'opacity, blur, backdropBlur, rotate, offset'],
            <String>[
              'Text',
              'color, fontSize, fontWeight, fontFamily, '
                  'letterSpacing, lineHeight, maxLines, overflow, decoration',
            ],
            <String>[
              'Interaction',
              'onTap, onPressed, onLongPress, onHold, onDoubleTap, '
                  'onSwipeLeft, onSwipeRight, onSwipeUp, onSwipeDown, onGesture, '
                  'hover, onHoverChanged, input, minimumTapTarget',
            ],
            <String>[
              'Accessibility',
              'semanticLabel, semanticHint, '
                  'semanticButton, semanticRole, semanticHeading',
            ],
            <String>[
              'Motion',
              'animate, revealOnScroll, liftOnHover, pressScale, interactive, '
                  'tilt, parallax, depth, motion, focusRing',
            ],
            <String>['Combining', 'modifier (a shared DVModifier)'],
          ],
        ),
      ],
    ),
    DocsSection(
      id: 'interaction',
      title: 'Make a box react to taps and hover',
      children: <Widget>[
        DocsCode('ui-interaction'),
        Bullets(<String>[
          'hover(...) layers a second modifier on while the pointer is over '
              'the box.',
          'animate(duration) eases between the two, and respects the '
              'reduced motion setting.',
          'semanticButton() tells assistive technology the text is a button.',
        ]),
      ],
    ),
    DocsSection(
      id: 'motion',
      title: 'Add depth and motion',
      children: <Widget>[
        DocsText(
          'Cards lift under the mouse, controls give a little under a press, '
          'and hero pictures turn toward the pointer. Each is one modifier.',
        ),
        DocsShell(<String>[
          'DVBox(card).depth(1).interactive();',
          'DVBox.stack([back.parallax(-6), photo.parallax(12)]).tilt();',
          'DVBox(section).revealOnScroll(order: index);',
          'DVBox(page).motion(const DVMotion(enabled: false));',
        ]),
        Bullets(<String>[
          'interactive() is liftOnHover() and pressScale() together: the card '
              'and link preset.',
          'tilt() follows the mouse only, so a phone never tilts; parallax(depth) '
              'layers inside drift with it.',
          'depth(0 to 5) is one soft shadow scale for every surface, and a lift '
              'deepens it by one level.',
          'Only transform and opacity change, so nothing around a box moves, '
              'and a screen reader or keyboard meets the same control.',
          'Reduced motion turns all of it off. So does motion: enabled: false '
              'under `dartvel` in pubspec.yaml, for the app, or .motion(...) for one page.',
          'A revealed section that is already on the first screen is never '
              'hidden: the server-rendered page stays as it is when the app takes over.',
        ]),
      ],
    ),
    DocsSection(
      id: 'choices',
      title: 'Pick one value or turn one thing on',
      children: <Widget>[
        DocsText(
          'DVChoice picks one of a few values. It draws chips that wrap '
          'onto more lines, or a menu for a longer list.',
        ),
        DocsCode('ui-choice'),
        DocsText(
          'DVSwitch turns one thing on or off. The whole row is the '
          'control.',
        ),
        DocsCode('ui-switch'),
        Bullets(<String>[
          'Each option is a button a screen reader hears as selected or '
              'not, and Tab and Space reach and pick every one.',
          'A switch is one Tab stop. Its label is its tooltip and its '
              'name, and its explanation is read as the hint.',
          'Without onChanged a switch shows its value and cannot be '
              'changed: a setting the device already decides.',
          'Both take the same chain as DVBox and DVText.',
        ]),
      ],
    ),
    DocsSection(
      id: 'gestures',
      title: 'Name the gesture',
      children: <Widget>[
        DocsText(
          'Each gesture is a modifier, on a box or on text, so there is '
          'no detector to build.',
        ),
        DocsShell(<String>[
          'DVBox(page).onSwipeUp(openDrawer);',
          'DVText(app.label).onTap(open).onLongPress(showMenu);',
          'DVBox(photo).onGesture(DVGesture(onUpdate: zoom));',
        ]),
        Bullets(<String>[
          'onLongPress runs the action; the tooltip still shows on hover and '
              'keyboard focus.',
          'onHold(onStart:, onEnd:) is for a control that works while it is held, '
              'a camera pad or push-to-talk: it ends however the press ends, and a '
              'screen reader is given a short pulse.',
          'A swipe is a quick fling. A slow drag is someone reading, so it is '
              'not a swipe.',
          'Each swipe is also offered to a screen reader as a scroll action, so '
              'nothing is touch-only.',
          'onGesture covers anything else: a drag, a pinch or a rotation, with '
              'its start, every update and its end.',
        ]),
      ],
    ),
    DocsSection(
      id: 'responsive',
      title: 'Adapt to the screen with context.screen',
      children: <Widget>[
        DocsCode('ui-responsive'),
        Bullets(<String>[
          'value(mobile:, tablet:, desktop:, wide:) picks by breakpoint and '
              'falls back to smaller sizes.',
          'The breakpoints are 840, 1200 and 1600 logical pixels.',
          'isMobile, isTablet, isDesktop, width, height and reducedMotion '
              'are there too.',
          'The whole app is drawn at a size that suits the screen. Phones, '
              'tablets and desktops are unchanged. A television or a 4K '
              'signage panel lays the app out as a 1280 by 720 screen and '
              'draws it larger, so it reads from across a room, and a watch '
              'lays it out 320 wide so nothing is cut off. '
              'DV.Platform.screen.screenClass and uiScale say what was '
              'chosen; dartvel: display: scaling: off in pubspec.yaml turns '
              'it off, and screen: billboard declares signage that is not 4K.',
          'Layouts adapt before you add a breakpoint. A row that is too '
              'wide for a watch or a phone stacks its children, and a grid '
              'drops columns.',
          'On a foldable, context.screen.folds says where the fold is and '
              'posture says book or tabletop. DVBox.twoPane puts one pane '
              'each side of it.',
          'On a tri-fold, DVBox.threePane puts one pane on each panel and '
              'nothing in a crease. Across one fold the first pane has a '
              'side and the other two share the other, or with oneFold: '
              'DVThreePaneFold.lastAlone the first two share and the third '
              'is alone. With no fold: three columns on a desktop, two on a '
              'tablet, stacked on a phone. Right-to-left languages start on '
              'the right, and a screen reader reads first to last.',
        ]),
        FoldDemo(),
      ],
    ),
    DocsSection(
      id: 'components',
      title: 'Write reusable widgets as functions',
      children: <Widget>[
        DocsText(
          'Annotate a private function with @DVFunctionalWidget. '
          'Dartvel generates a widget class with a const constructor.',
        ),
        DocsCode('ui-functional-widget'),
        DocsText(
          'Prefer classes? Every sample written as a function has a '
          'Class tab beside it. A page is a class extending '
          'DVClassWidget with @DVPage on it, and a reusable widget is a '
          'DVClassWidget without it. Both shapes build and route the same '
          'way; Class widgets has the details.',
        ),
        DocsText(
          'Every page scrolls with nothing added. A page taller than the '
          'screen scrolls by wheel, trackpad, touch, keyboard and scrollbar, '
          'and Tab scrolls the focused control into view. A page that scrolls '
          'itself (a ListView, a scrollable DVBox list) or fills the screen '
          '(an Expanded in a column, a Scaffold, a map) is left as it is, so '
          'there is never a scroll inside a scroll. That holds whatever the '
          'layout does: in a layout whose page area is an Expanded over a '
          'bottom bar, a tall page scrolls in that area, with its button above '
          'the bar. Back and forward return a '
          'page to where the reader left it. Write @DVPage(scroll: false) for a '
          'page that must never scroll. The scrollbar shows on desktop and is '
          'left out on phones, tablets and touch screens.',
        ),
        DocsText(
          'Every page also stays inside the safe area with nothing added: '
          'clear of the status bar, a notch, the navigation bar and, in a '
          'browser, the notch and home indicator a phone reports. The '
          'background still reaches the edges. Inside a page the screen size '
          'is the safe part of the screen, so a layout sized from it fits '
          'without subtracting anything. A page needs no SafeArea of its own. '
          'Write @DVPage(safeArea: false) for a page meant to fill the whole '
          'screen, such as a camera view.',
        ),
        DocsText(
          'A long page can have a round "To the bottom / Back to top" '
          'button at its bottom right: write @DVFunctionalWidget(pageScrollToTop: '
          'true), or pass pageScrollToTop: true to a DVClassWidget or a '
          'DartvelLayout (a layout turns it on for every page inside it). '
          'It is an attribute, so nothing is nested round the page, and it '
          'takes the colours of the app theme. It sits at the bottom right of '
          'the page\'s scroll view, so a bottom navigation bar under the page '
          'keeps every tab uncovered, and it stays above the safe area on a '
          'phone.',
        ),
      ],
    ),
    DocsSection(
      id: 'theme',
      title: 'Theme: your colours, light and dark',
      children: <Widget>[
        DocsCode('ui-theme'),
        DocsText(
          'DV.Theme.setMode switches the running app to light, dark or system '
          '(follow the device) on the next frame. The page, its route and '
          'what was typed into it stay; only the colours change, with the '
          'theme\'s own short fade. DV.Theme.mode is the current choice, and '
          'DV.Theme.watch(context) returns it and rebuilds the widget when it '
          'changes, for a settings control that shows it. The choice lasts '
          'until the app is closed: to keep it, save it and call setMode again '
          'from a @DVBoot function. An app with its own @DVAppRoot follows it '
          'when its MaterialApp keeps themeMode on system (parts.themeMode).',
        ),
        DocsText(
          'Give the app its own colours once, under dartvel.theme in '
          'pubspec.yaml, for light and dark. Everything the framework draws '
          'for the app then uses them: pages, the preview card a link shows on '
          'hover, menus, tooltips and Studio. Each colour is optional and '
          'keeps the default when left out. A misspelt name or a colour that '
          'is not #RRGGBB stops the build. An app with its own @DVAppRoot sets '
          'its theme there instead, and can start from dvProjectTheme.',
        ),
        DocsYaml('yaml-theme'),
        DocsText(
          'A link preview card always uses the app\'s theme, the one the link '
          'itself is drawn in, including a module\'s or a page\'s own theme. A '
          'card about another site shows that site\'s title and picture, never '
          'its colours.',
        ),
        DocsStatus(
          'Theme',
          missing: <String>[
            'Design tokens beyond colours, fonts, per-tenant themes and icon '
                'generation are not built yet.',
          ],
        ),
      ],
    ),
    DocsSection(
      id: 'status',
      title: 'Status',
      children: <Widget>[DocsStatus('UI'), DocsStatus('Styling')],
    ),
  ],
);
