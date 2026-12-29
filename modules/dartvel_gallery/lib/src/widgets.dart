/// The gallery's pages, drawn from the same values the server-rendered
/// documents are written from. Every colour is the application's theme,
/// light or dark; nothing here has a palette of its own.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Theme, ColorScheme;

import '../dartvel_client/dartvel_client.dart';
import 'gallery.dart';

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
Widget galleryFrame(BuildContext context, List<Widget> children, {double maxWidth = 1200}) => DVBox(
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

/// One photo, as large as the screen allows, with the way back and on.
Widget galleryPhotoView(BuildContext context, GalleryPhotoPage page) {
  final Size screen = MediaQuery.sizeOf(context);
  final double most = screen.height * 0.7;
  // At its own shape when its size is known: as wide as the column allows,
  // no taller than most of the screen. Unknown, a box most of the screen tall.
  final int? pictureWidth = page.photo.width;
  final int? pictureHeight = page.photo.height;
  final double column = screen.width - 32 < 1000 ? screen.width - 32 : 1000;
  final double tall = pictureWidth != null && pictureHeight != null && pictureWidth > 0 && pictureHeight > 0
      ? (column * pictureHeight / pictureWidth).clamp(0, most).toDouble()
      : (most < 280 ? 280 : most);
  final double wide = pictureWidth != null && pictureHeight != null && pictureWidth > 0 && pictureHeight > 0 ? tall * pictureWidth / pictureHeight : column;
  return galleryFrame(context, <Widget>[
    galleryLink(context, 'Back to ${page.album.title}', galleryAlbumPath(page.album.slug)),
    DVBox(galleryPicture(page.photo.image, page.alt, width: wide, height: tall, fit: BoxFit.cover)).modifier(const DVModifier().align(Alignment.center)),
    DVBox.list(<Widget>[
      galleryHeading(context, page.heading),
      galleryMuted(context, page.placeLabel),
    ], spacing: 8),
    DVBox.wrap(<Widget>[
      if (page.previous != null) galleryLink(context, 'Previous photo', galleryPhotoPath(page.album.slug, page.previous!.id)),
      if (page.next != null) galleryLink(context, 'Next photo', galleryPhotoPath(page.album.slug, page.next!.id)),
    ], spacing: 24),
  ], maxWidth: 1000);
}

/// Loads the album at [slug] for a page.
DVSignal<GalleryLoaded<GalleryAlbumPage>> galleryLoadAlbum(BuildContext context, String slug) => galleryLoad<GalleryAlbumPage>(
      context,
      slug,
      () => galleryAlbum(slug: slug, fromJson: (Object? json) => GalleryAlbumPage.fromJson((json as Map).cast<String, Object?>())),
    );
