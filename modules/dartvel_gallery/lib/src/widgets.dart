/// The gallery's pages, drawn from the same values the server-rendered
/// documents are written from. Every colour is the application's theme,
/// light or dark; nothing here has a palette of its own.
library;

import 'dart:async';

import 'package:flutter/services.dart' show KeyDownEvent, KeyEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Theme, ThemeData, ColorScheme;

import '../dartvel_client/dartvel_client.dart';
import 'gallery.dart';
import 'views.dart' show GalleryPhotoView;

/// [own], a path of the gallery's (`/albums/x`), where the parent serves it.
String galleryHref(String own) => DV.Modules.maybeGet('gallery')?.resolve(own) ?? own;

/// What a page has fetched so far for [key].
class const GalleryLoaded<T>({final T? value, final Object? error, final String key = ''});

/// Fetches once per [key] into a signal; a reply for a key that is no longer
/// current is dropped, so a slow answer never overwrites a newer one.
DVSignal<GalleryLoaded<T>> galleryLoad<T>(BuildContext context, String key, Future<T> Function() fetch) {
  final DVSignal<GalleryLoaded<T>> state = context.signal<GalleryLoaded<T>>(GalleryLoaded<T>());
  if (state.value.key != key) {
    scheduleMicrotask(() async {
      if (state.read().key == key) return;
      state.value = GalleryLoaded<T>(key: key, value: state.read().value);
      try {
        final T value = await fetch();
        if (state.read().key == key) state.value = GalleryLoaded<T>(key: key, value: value);
      } catch (error) {
        if (state.read().key == key) state.value = GalleryLoaded<T>(key: key, error: error);
      }
    });
  }
  return state;
}

ColorScheme _scheme(BuildContext context) => Theme.of(context).colorScheme;

/// The page frame: a bounded width with the outer margins of the scale.
Widget galleryFrame(BuildContext context, List<Widget> children, {double maxWidth = galleryContentWidth}) => DVBox(
      DVBox.list(children, spacing: 24).modifier(const DVModifier().maxWidth(maxWidth).width(double.infinity)),
    ).modifier(const DVModifier().paddingSymmetric(horizontal: 16, vertical: 32).align(Alignment.topCenter));

Widget galleryMuted(BuildContext context, String text) =>
    DVText(text).modifier(const DVModifier().color(_scheme(context).onSurfaceVariant).fontSize(14).lineHeight(1.4));

Widget galleryHeading(BuildContext context, String text) => DVText(text).modifier(
      const DVModifier().semanticHeading(1).fontSize(36).fontWeight(FontWeight.w800).lineHeight(1.15).color(_scheme(context).onSurface),
    );

/// A text link to another page of the gallery.
/// As wide as its words: in a list, which stretches its children, a bare
/// link would take the whole column, and so would its focus highlight.
Widget galleryLink(BuildContext context, String label, String own, {String? name}) => DVBox.wrap(<Widget>[
      DVNavLink(
        to: DVRouteTarget(galleryHref(own)),
        padding: EdgeInsets.zero,
        semanticLabel: name,
        child: DVText(label).modifier(const DVModifier().color(_scheme(context).primary).fontSize(15).fontWeight(FontWeight.w600)),
      ),
    ]);

/// The note a page shows while its data is on its way, or why it is not.
Widget galleryNote(BuildContext context, Object? error, {String what = 'gallery'}) => galleryMuted(
      context,
      error == null ? 'Loading the $what…' : 'The $what could not be loaded. Check your connection and try again.',
    );

/// A picture at [address], [height] tall (its space kept while it loads).
Widget galleryPicture(String address, String alt, {double? width, double? height, BoxFit fit = BoxFit.cover}) => DVBox.image(
      DVImage.network(address, alt: alt),
      alt: alt,
      width: width,
      height: height,
      fit: fit,
      modifier: const DVModifier().rounded(12).clipContent(),
    );

/// A page whose data is on its way (or failed): its heading first, so the
/// page has one in the build's capture and for a screen reader, then a
/// note, and [back] as a link to the album list.
Widget galleryWaiting(BuildContext context, {required String heading, required Object? error, String? back}) => galleryFrame(context, <Widget>[
      if (back != null) galleryLink(context, back, '/'),
      galleryHeading(context, heading),
      galleryNote(context, error, what: heading.toLowerCase()),
    ]);

int _columns(BuildContext context) => galleryColumns(MediaQuery.sizeOf(context).width);

/// The album list.
Widget galleryAlbumsView(BuildContext context, List<GalleryAlbumCard> cards, {required String title, String description = ''}) {
  final ColorScheme scheme = _scheme(context);
  return galleryFrame(context, <Widget>[
    DVBox.list(<Widget>[
      galleryHeading(context, title),
      if (description.isNotEmpty) DVText(description).modifier(const DVModifier().fontSize(18).lineHeight(1.5).color(scheme.onSurfaceVariant)),
    ], spacing: 12),
    if (cards.isEmpty) galleryMuted(context, 'No albums yet.'),
    if (cards.isNotEmpty)
      DVBox.grid(<Widget>[
        for (final GalleryAlbumCard card in cards)
          DVNavLink(
            to: DVRouteTarget(galleryHref(galleryAlbumPath(card.album.slug))),
            padding: EdgeInsets.zero,
            semanticLabel: '${card.album.title}, ${card.countLabel}',
            child: DVBox.list(<Widget>[
              if (card.cover.isNotEmpty)
                galleryPicture(card.cover, card.coverAlt.isEmpty ? card.album.title : card.coverAlt, height: 240)
              else
                DVBox(galleryMuted(context, 'No photos yet'))
                    .modifier(const DVModifier().height(240).backgroundColor(scheme.surfaceContainerHighest).rounded(12).centered()),
              DVText(card.album.title).modifier(const DVModifier().semanticHeading(2).fontSize(20).fontWeight(FontWeight.w700).color(scheme.onSurface)),
              galleryMuted(context, card.countLabel),
              if (card.album.description.isNotEmpty)
                DVText(card.album.description).modifier(const DVModifier().fontSize(15).lineHeight(1.45).maxLines(2).color(scheme.onSurface)),
            ], spacing: 8),
          ),
      ], columns: _columns(context), responsive: false, spacing: 24),
  ]);
}

/// Whether [photoId] is the photo the lightbox just closed on. Once: the
/// next time the album is drawn, nothing is focused for it.
bool _returnsTo(String photoId) {
  if (galleryReturnPhoto != photoId) return false;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (galleryReturnPhoto == photoId) galleryReturnPhoto = null;
  });
  return true;
}

/// One album: its photos in a grid, each opening its own page.
Widget galleryAlbumView(BuildContext context, GalleryAlbumPage page) {
  final ColorScheme scheme = _scheme(context);
  return galleryFrame(context, <Widget>[
    galleryLink(context, 'All albums', '/'),
    DVBox.list(<Widget>[
      galleryHeading(context, page.album.title),
      if (page.album.description.isNotEmpty)
        DVText(page.album.description).modifier(const DVModifier().fontSize(18).lineHeight(1.5).color(scheme.onSurfaceVariant)),
      galleryMuted(context, page.photos.length == 1 ? '1 photo' : '${page.photos.length} photos'),
    ], spacing: 12),
    if (page.photos.isEmpty) galleryMuted(context, 'No photos in this album yet.'),
    if (page.photos.isNotEmpty)
      DVBox.grid(<Widget>[
        for (int i = 0; i < page.photos.length; i++)
          DVBox.list(<Widget>[
            DVNavLink(
              to: DVRouteTarget(galleryHref(galleryPhotoPath(page.album.slug, page.photos[i].id))),
              padding: EdgeInsets.zero,
              // Back from a photo's lightbox: its tile has the focus again.
              autofocus: _returnsTo(page.photos[i].id),
              semanticLabel: 'Open ${page.altAt(i)}',
              child: DVBox(galleryPicture(page.photos[i].image, page.altAt(i), height: 260))
                  .modifier(const DVModifier().tooltip('Open ${page.altAt(i)}')),
            ),
            if (page.photos[i].caption.isNotEmpty)
              DVText(page.photos[i].caption).modifier(const DVModifier().fontSize(14).lineHeight(1.4).color(scheme.onSurfaceVariant)),
          ], spacing: 8),
      ], columns: _columns(context), responsive: false, spacing: 16),
  ]);
}

/// The lightbox, for whatever needs to find it.
const Key galleryLightboxKey = ValueKey<String>('gallery-lightbox');

/// The photo the lightbox was last showing, which the album focuses when it
/// opens again so a keyboard or screen-reader user is back where they were.
String? galleryReturnPhoto;

void _galleryGo(String own) => DV.Navigation.navigate(DVRouteTarget(galleryHref(own)));

/// One photo, full-screen over the app, with the way back and on.
///
/// The photo's own page is the lightbox: the previous and next photo, by the
/// links, the left and right arrow keys or a swipe, and Escape or "Back to"
/// for the album, are each a navigation to that page's address, so Back,
/// Forward and a pasted link all land on the photo they name. [navigate]
/// goes to a path of the gallery's (`/albums/x/y`); the router by default.
Widget galleryPhotoView(BuildContext context, GalleryPhotoPage page, {void Function(String own)? navigate}) =>
    GalleryLightbox(page: page, navigate: navigate ?? _galleryGo);

/// See [galleryPhotoView].
class GalleryLightbox extends StatefulWidget {
  const GalleryLightbox({super.key, required this.page, required this.navigate});

  final GalleryPhotoPage page;
  final void Function(String own) navigate;

  @override
  State<GalleryLightbox> createState() => _GalleryLightboxState();
}

class _GalleryLightboxState extends State<GalleryLightbox> {
  final OverlayPortalController _portal = OverlayPortalController();
  final FocusScopeNode _scope = FocusScopeNode(debugLabel: 'Gallery lightbox');

  @override
  void initState() {
    super.initState();
    _portal.show();
    // Taken, not waited for: autofocus only fills an empty scope, and in a
    // browser the tile that was clicked still has the focus.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_scope.hasFocus) _scope.requestFocus();
    });
  }

  @override
  void dispose() {
    // However it closes -- Escape, the link, Back -- the album focuses the
    // photo it was showing.
    galleryReturnPhoto = widget.page.photo.id;
    _scope.dispose();
    super.dispose();
  }

  GalleryPhotoPage get _page => widget.page;

  void _previous() {
    final GalleryPhotoView? previous = _page.previous;
    if (previous != null) widget.navigate(galleryPhotoPath(_page.album.slug, previous.id));
  }

  void _next() {
    final GalleryPhotoView? next = _page.next;
    if (next != null) widget.navigate(galleryPhotoPath(_page.album.slug, next.id));
  }

  void _close() {
    galleryReturnPhoto = _page.photo.id;
    widget.navigate(galleryAlbumPath(_page.album.slug));
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final LogicalKeyboardKey key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowLeft && _page.previous != null) {
      _previous();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight && _page.next != null) {
      _next();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      _close();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // Over the whole app, its header included: the root overlay, so a layout
  // around a nested router is covered too. The page underneath keeps the
  // address; what is drawn is the lightbox.
  @override
  Widget build(BuildContext context) => OverlayPortal(
        overlayLocation: OverlayChildLocation.rootOverlay,
        controller: _portal,
        overlayChildBuilder: _lightbox,
        child: const SizedBox.shrink(),
      );

  Widget _lightbox(BuildContext context) {
    final ThemeData app = Theme.of(context);
    // Dark whatever the app's mode, as a photo viewer is, in the app's own
    // colours: its scheme's dark side, from its primary colour.
    final ColorScheme dark = app.colorScheme.brightness == Brightness.dark
        ? app.colorScheme
        : ColorScheme.fromSeed(seedColor: app.colorScheme.primary, brightness: Brightness.dark);
    return Theme(
      data: app.colorScheme.brightness == Brightness.dark ? app : _darkFrom(app, dark),
      child: Semantics(
        key: galleryLightboxKey,
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: '${_page.placeLabel} in ${_page.album.title}',
        hint: 'Left and right arrow keys for the previous and next photo, Escape to go back',
        // Nothing of the app behind it is read out while it is open.
        child: BlockSemantics(
          child: FocusScope(
            node: _scope,
            autofocus: true,
            onKeyEvent: _key,
            child: DVBox(
              Builder(builder: (BuildContext themed) => _content(themed)),
            ).modifier(
              const DVModifier()
                  .backgroundColor(dark.surface)
                  .onSwipeLeft(_next)
                  .onSwipeRight(_previous),
            ),
          ),
        ),
      ),
    );
  }

  /// A whole dark theme, not a light one with a dark scheme: canvas, card and
  /// text colours follow the scheme, so what the framework draws in the
  /// lightbox -- a link's preview card, a tooltip -- is dark and readable. The
  /// app's fonts and density are kept.
  static ThemeData _darkFrom(ThemeData app, ColorScheme dark) => ThemeData(
        useMaterial3: app.useMaterial3,
        colorScheme: dark,
        visualDensity: app.visualDensity,
        platform: app.platform,
      ).copyWith(
        textTheme: app.textTheme.apply(bodyColor: dark.onSurface, displayColor: dark.onSurface, decorationColor: dark.onSurface),
        primaryTextTheme: app.primaryTextTheme.apply(bodyColor: dark.onPrimary, displayColor: dark.onPrimary),
      );

  Widget _content(BuildContext context) {
    final GalleryPhotoPage page = _page;
    final Size screen = MediaQuery.sizeOf(context);
    final double most = screen.height * 0.7;
    // At its own shape when its size is known: as wide as the column allows,
    // no taller than most of the screen. Unknown, a box most of the screen tall.
    final int? pictureWidth = page.photo.width;
    final int? pictureHeight = page.photo.height;
    final double column = screen.width - 32 < 1000 ? screen.width - 32 : 1000;
    final bool sized = pictureWidth != null && pictureHeight != null && pictureWidth > 0 && pictureHeight > 0;
    final double tall = sized ? (column * pictureHeight / pictureWidth).clamp(0, most).toDouble() : (most < 280 ? 280 : most);
    final double wide = sized ? tall * pictureWidth / pictureHeight : column;
    return SizedBox.expand(
      child: SingleChildScrollView(
        child: galleryFrame(context, <Widget>[
          galleryLink(context, 'Back to ${page.album.title}', galleryAlbumPath(page.album.slug)),
          DVBox(galleryPicture(page.photo.image, page.alt, width: wide, height: tall, fit: BoxFit.contain))
              .modifier(const DVModifier().align(Alignment.center)),
          DVBox.list(<Widget>[
            galleryHeading(context, page.heading),
            galleryMuted(context, page.placeLabel),
          ], spacing: 8),
          DVBox.wrap(<Widget>[
            if (page.previous != null) galleryLink(context, 'Previous photo', galleryPhotoPath(page.album.slug, page.previous!.id)),
            if (page.next != null) galleryLink(context, 'Next photo', galleryPhotoPath(page.album.slug, page.next!.id)),
          ], spacing: 24),
        ], maxWidth: 1000),
      ),
    );
  }
}

/// Loads the album at [slug] for a page.
DVSignal<GalleryLoaded<GalleryAlbumPage>> galleryLoadAlbum(BuildContext context, String slug) => galleryLoad<GalleryAlbumPage>(
      context,
      slug,
      () => galleryAlbum(slug: slug, fromJson: (Object? json) => GalleryAlbumPage.fromJson((json as Map).cast<String, Object?>())),
    );
