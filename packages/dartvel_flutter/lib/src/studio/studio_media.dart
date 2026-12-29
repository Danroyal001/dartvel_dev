part of 'studio_server.dart';

// Studio's Media screen: the pictures and files the application keeps in
// DV.FileStorage, to upload, search, describe, reuse and delete, each at its
// own address (`<mount>/media/<key>`); and the picker the page builder's image
// and a data model's picture fields open to choose one of them instead of
// typing an address. The server side is dartvel_core's studio_media.dart.

/// One file in the Media library, as Studio's API answers it.
class DVStudioMediaItem {
  const DVStudioMediaItem({
    required this.key,
    required this.name,
    this.contentType,
    this.size,
    this.width,
    this.height,
    this.alt,
    this.uploadedBy,
    this.uploadedAt,
    this.catalogued = true,
    this.link,
  });

  factory DVStudioMediaItem.fromJson(Map<String, Object?> json) =>
      DVStudioMediaItem(
        key: '${json['key']}',
        name: '${json['name'] ?? json['key']}',
        contentType: json['contentType'] as String?,
        size: (json['size'] as num?)?.toInt(),
        width: (json['width'] as num?)?.toInt(),
        height: (json['height'] as num?)?.toInt(),
        alt: json['alt'] as String?,
        uploadedBy: json['uploadedBy'] as String?,
        uploadedAt: json['uploadedAt'] as String?,
        catalogued: json['catalogued'] != false,
        link: json['link'] as String?,
      );

  /// Where it is in storage.
  final String key;

  /// The name it was uploaded with.
  final String name;
  final String? contentType;
  final int? size;
  final int? width;
  final int? height;

  /// What the picture shows, for somebody who cannot see it.
  final String? alt;
  final String? uploadedBy;
  final String? uploadedAt;

  /// False for a file found in storage that was never catalogued.
  final bool catalogued;

  /// The address every visitor may read it at, or null when it is not
  /// served publicly.
  final String? link;

  bool get isImage => contentType?.startsWith('image/') ?? false;

  /// Its size as a person reads it.
  String get sizeLabel => size == null ? '' : core.dvBackupSize(size!);
}

/// A file picked to upload: its name and its bytes.
class DVStudioMediaUpload {
  const DVStudioMediaUpload({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;
}

/// Asks the person for one file with the device's own picker: the browser's
/// file chooser on the web. Null when they cancel or there is no picker.
Future<DVStudioMediaUpload?> dvStudioPickUpload() async {
  if (!DV.Platform.media.canPick) return null;
  final Object? answer = await DVNativeBridge.require<Object?>(
    'media.pick',
    dvPickArguments(type: 'file', types: const <String>[], multiple: false),
  );
  for (final Object? item in answer is List ? answer : const <Object?>[]) {
    if (item is! Map) continue;
    final Object? bytes = item['bytes'];
    final Object? path = item['path'];
    final String name = '${item['name'] ?? (path is String ? path.split(RegExp(r'[\\/]')).last : 'file')}';
    if (bytes is List<int>) {
      return DVStudioMediaUpload(
        name: name,
        bytes: bytes is Uint8List ? bytes : Uint8List.fromList(bytes),
      );
    }
    if (path is String && path.isNotEmpty) {
      final Uint8List read = await DV.Platform.media.readCapture(DVFile(
        path: path,
        mimeType: '${item['mimeType'] ?? 'application/octet-stream'}',
      ));
      return DVStudioMediaUpload(name: name, bytes: read);
    }
  }
  return null;
}

/// The Media library's calls on the backend Studio is served by.
extension DVStudioMediaRequests on DVStudioClient {
  static String _key(String key) => Uri.encodeComponent(key);

  /// A page of files whose name, key or alt text contains [search].
  Future<({List<DVStudioMediaItem> files, int total, int maxBytes})> media({
    String search = '',
    int offset = 0,
    int limit = 60,
  }) async {
    final Map<String, Object?> body = _map(await _send(
      'GET',
      'api/media?search=${Uri.encodeQueryComponent(search)}'
          '&offset=$offset&limit=$limit',
    ));
    return (
      files: <DVStudioMediaItem>[
        for (final Map<String, Object?> file in _list(body, 'files'))
          DVStudioMediaItem.fromJson(file),
      ],
      total: (body['total'] as num?)?.toInt() ?? 0,
      maxBytes: (body['maxBytes'] as num?)?.toInt() ?? 0,
    );
  }

  /// One file, with the routes of the pages that show it.
  Future<({DVStudioMediaItem file, List<String> usedOn})> mediaFile(
      String key) async {
    final Map<String, Object?> body =
        _map(await _send('GET', 'api/media/${_key(key)}'));
    return (
      file: DVStudioMediaItem.fromJson(_map(body['file'])),
      usedOn: <String>[
        for (final Object? route in (body['usedOn'] as List?) ?? const <Object?>[])
          '$route',
      ],
    );
  }

  /// Uploads [bytes] as [name].
  Future<DVStudioMediaItem> uploadMedia(String name, List<int> bytes) async =>
      DVStudioMediaItem.fromJson(_map(_map(await _send(
        'POST',
        'api/media',
        body: <String, Object?>{'name': name, 'data': base64Encode(bytes)},
      ))['file']));

  /// Sets the alt text of [key].
  Future<DVStudioMediaItem> describeMedia(String key, String alt) async =>
      DVStudioMediaItem.fromJson(_map(_map(await _send(
        'PUT',
        'api/media/${_key(key)}',
        body: <String, Object?>{'alt': alt},
      ))['file']));

  /// Deletes [key]; refused while a page uses it unless [force].
  Future<void> deleteMedia(String key, {bool force = false}) => _send(
      'DELETE', 'api/media/${_key(key)}${force ? '?force=true' : ''}');

  /// The bytes of [key].
  Future<Uint8List> mediaBytes(String key) async {
    final Map<String, Object?> body =
        _map(await _send('GET', 'api/media/${_key(key)}/data'));
    return base64Decode('${body['data'] ?? ''}');
  }
}

/// The Media library this Studio can choose files from, for the controls
/// deeper in the tree that offer "Choose from Media": the page builder's
/// picture source and a data model's picture fields. Absent where Studio has
/// no server to keep files on, and those controls are then not drawn.
class DVStudioMediaScope extends InheritedWidget {
  const DVStudioMediaScope({
    super.key,
    required this.client,
    this.pickUpload = dvStudioPickUpload,
    required super.child,
  });

  final DVStudioClient client;

  /// How a file to upload is asked for.
  final Future<DVStudioMediaUpload?> Function() pickUpload;

  static DVStudioMediaScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DVStudioMediaScope>();

  @override
  bool updateShouldNotify(DVStudioMediaScope oldWidget) =>
      oldWidget.client != client;
}

/// Opens the Media library as a dialog and answers the file chosen, or null.
/// [imagesOnly] lists pictures alone, for a control that shows one.
Future<DVStudioMediaItem?> dvStudioPickMedia(
  BuildContext context, {
  DVStudioClient? client,
  bool imagesOnly = true,
  Future<DVStudioMediaUpload?> Function()? pickUpload,
}) {
  final DVStudioMediaScope? scope = DVStudioMediaScope.maybeOf(context);
  final DVStudioClient? library = client ?? scope?.client;
  if (library == null) return Future<DVStudioMediaItem?>.value();
  return showDialog<DVStudioMediaItem>(
    context: context,
    builder: (BuildContext dialog) => Dialog(
      backgroundColor: DVStudioStyle.surface,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 620),
        child: DVStudioMediaBrowser(
          client: library,
          imagesOnly: imagesOnly,
          pickUpload: pickUpload ?? scope?.pickUpload ?? dvStudioPickUpload,
          title: 'Choose from Media',
          onChoose: (DVStudioMediaItem file) => Navigator.of(dialog).pop(file),
          onClose: () => Navigator.of(dialog).pop(),
        ),
      ),
    ),
  );
}

/// The "Choose from Media" button beside a picture's address, drawn only
/// where Studio has a Media library. [onChosen] gets the file.
class DVStudioMediaChooseButton extends StatelessWidget {
  const DVStudioMediaChooseButton({
    super.key,
    required this.onChosen,
    this.imagesOnly = true,
  });

  final ValueChanged<DVStudioMediaItem> onChosen;
  final bool imagesOnly;

  @override
  Widget build(BuildContext context) {
    if (DVStudioMediaScope.maybeOf(context) == null) {
      return const SizedBox.shrink();
    }
    return DVStudioIconButton(
      icon: Icons.photo_library_outlined,
      tooltip: 'Choose from Media',
      onTap: () async {
        final DVStudioMediaItem? file =
            await dvStudioPickMedia(context, imagesOnly: imagesOnly);
        if (file != null) onChosen(file);
      },
    );
  }
}

/// The address a page should use for [file]: its public link, or its storage
/// key where it has none.
String dvStudioMediaAddress(DVStudioMediaItem file) => file.link ?? file.key;

/// The Media screen.
class DVStudioMediaSection extends StatefulWidget {
  const DVStudioMediaSection({
    super.key,
    required this.client,
    this.file,
    this.onSelect,
    this.pickUpload = dvStudioPickUpload,
  });

  final DVStudioClient client;

  /// The key the address names, or null for the library itself.
  final String? file;

  /// Called with the key chosen, so the address can follow.
  final void Function(String? key)? onSelect;

  /// How a file to upload is asked for.
  final Future<DVStudioMediaUpload?> Function() pickUpload;

  @override
  State<DVStudioMediaSection> createState() => _DVStudioMediaSectionState();
}

class _DVStudioMediaSectionState extends State<DVStudioMediaSection> {
  String? _selected;
  int _version = 0;

  @override
  void initState() {
    super.initState();
    _selected = widget.file;
  }

  @override
  void didUpdateWidget(DVStudioMediaSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.file != widget.file) _selected = widget.file;
  }

  void _select(String? key) {
    setState(() => _selected = key);
    widget.onSelect?.call(key);
  }

  @override
  Widget build(BuildContext context) {
    final Widget browser = DVStudioMediaBrowser(
      key: ValueKey<int>(_version),
      client: widget.client,
      pickUpload: widget.pickUpload,
      title: 'Media',
      selected: _selected,
      onChoose: (DVStudioMediaItem file) => _select(file.key),
    );
    final String? selected = _selected;
    if (selected == null) return browser;
    final Widget detail = _DVStudioMediaDetail(
      key: ValueKey<String>('dv-studio-media-detail-$selected'),
      client: widget.client,
      fileKey: selected,
      onClose: () => _select(null),
      onChanged: () => setState(() => _version++),
      onDeleted: () {
        _version++;
        _select(null);
      },
    );
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) =>
          constraints.maxWidth < 720
              ? detail
              : Row(
                  crossAxisAlignment: .stretch,
                  children: <Widget>[
                    Expanded(child: browser),
                    Container(
                      width: 340,
                      decoration: const BoxDecoration(
                        border: Border(left: BorderSide(color: DVStudioStyle.line)),
                      ),
                      child: detail,
                    ),
                  ],
                ),
    );
  }
}

/// The library as a searchable grid with an upload button: the Media
/// screen's main pane and the picker's dialog.
class DVStudioMediaBrowser extends StatefulWidget {
  const DVStudioMediaBrowser({
    super.key,
    required this.client,
    required this.onChoose,
    required this.pickUpload,
    this.title = 'Media',
    this.imagesOnly = false,
    this.selected,
    this.onClose,
  });

  final DVStudioClient client;
  final ValueChanged<DVStudioMediaItem> onChoose;
  final Future<DVStudioMediaUpload?> Function() pickUpload;
  final String title;
  final bool imagesOnly;
  final String? selected;
  final VoidCallback? onClose;

  @override
  State<DVStudioMediaBrowser> createState() => _DVStudioMediaBrowserState();
}

class _DVStudioMediaBrowserState extends State<DVStudioMediaBrowser> {
  static const int _page = 60;

  List<DVStudioMediaItem>? _files;
  int _total = 0;
  int _maxBytes = 0;
  String _search = '';
  String? _error;
  String? _notice;
  bool _uploading = false;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    final String search = _search;
    try {
      final ({List<DVStudioMediaItem> files, int total, int maxBytes}) page =
          await widget.client.media(
        search: search,
        offset: more ? (_files?.length ?? 0) : 0,
        limit: _page,
      );
      if (!mounted || search != _search) return;
      setState(() {
        _files = <DVStudioMediaItem>[
          if (more) ...?_files,
          ...page.files,
        ];
        _total = page.total;
        _maxBytes = page.maxBytes;
        _error = null;
      });
    } on Object catch (error) {
      if (mounted) {
        setState(() => _error =
            error is DVStudioRemoteError ? error.message : '$error');
      }
    }
  }

  void _searchFor(String text) {
    _search = text;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () => unawaited(_load()));
  }

  Future<void> _upload() async {
    setState(() => _notice = null);
    final DVStudioMediaUpload? picked;
    try {
      picked = await widget.pickUpload();
    } on Object catch (error) {
      if (mounted) setState(() => _notice = 'The file could not be read: $error');
      return;
    }
    if (picked == null || !mounted) return;
    if (_maxBytes > 0 && picked.bytes.length > _maxBytes) {
      setState(() => _notice =
          '${picked!.name} is ${core.dvBackupSize(picked.bytes.length)}; '
          'the largest file taken is ${core.dvBackupSize(_maxBytes)}.');
      return;
    }
    setState(() => _uploading = true);
    try {
      final DVStudioMediaItem file =
          await widget.client.uploadMedia(picked.name, picked.bytes);
      if (!mounted) return;
      setState(() => _notice = 'Uploaded ${file.name}.');
      await _load();
      widget.onChoose(file);
    } on DVStudioRemoteError catch (error) {
      if (mounted) setState(() => _notice = error.message);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<DVStudioMediaItem>? all = _files;
    final List<DVStudioMediaItem>? files = all == null
        ? null
        : widget.imagesOnly
            ? all.where((DVStudioMediaItem f) => f.isImage).toList()
            : all;
    return Column(
      crossAxisAlignment: .stretch,
      children: <Widget>[
        DVStudioStyle.panelHeader(
          title: widget.title,
          subtitle: all == null ? null : '$_total ${_total == 1 ? 'file' : 'files'}',
          actions: <Widget>[
            DVStudioControl(
              key: const ValueKey<String>('dv-studio-media-upload'),
              label: _uploading ? 'Uploading…' : 'Upload',
              icon: Icons.upload_outlined,
              enabled: !_uploading,
              primary: true,
              onTap: _uploading ? null : () => unawaited(_upload()),
            ),
            DVStudioIconButton(
              key: const ValueKey<String>('dv-studio-media-refresh'),
              icon: Icons.refresh,
              tooltip: 'Refresh',
              onTap: () => unawaited(_load()),
            ),
            if (widget.onClose != null)
              DVStudioIconButton(
                key: const ValueKey<String>('dv-studio-media-close'),
                icon: Icons.close,
                tooltip: 'Close',
                onTap: widget.onClose,
              ),
          ],
        ),
        Padding(
          padding: const .fromLTRB(DVStudioStyle.space4, DVStudioStyle.space3,
              DVStudioStyle.space4, 0),
          child: DVStudioTextInput(
            key: const ValueKey<String>('dv-studio-media-search'),
            icon: Icons.search,
            placeholder: 'Search by name or alt text',
            semanticLabel: 'Search media',
            onChanged: _searchFor,
          ),
        ),
        if (_notice != null)
          Padding(
            padding: const .fromLTRB(DVStudioStyle.space4, DVStudioStyle.space2,
                DVStudioStyle.space4, 0),
            child: DVStudioStyle.body(_notice!, color: DVStudioStyle.muted),
          ),
        Expanded(
          child: files == null
              ? (_error == null
                  ? DVStudioStyle.placeholder('Loading media…')
                  : DVStudioStyle.emptyState(
                      icon: Icons.cloud_off_outlined,
                      title: 'The server did not answer',
                      message: _error,
                    ))
              : files.isEmpty
                  ? DVStudioStyle.emptyState(
                      icon: Icons.photo_library_outlined,
                      title: _search.isEmpty ? 'No files yet' : 'Nothing matches',
                      message: _search.isEmpty
                          ? 'Upload a picture or a document to use it on any '
                              'page of this app.'
                          : 'No file has "$_search" in its name or alt text.',
                    )
                  : LayoutBuilder(
                      builder: (BuildContext context, BoxConstraints box) {
                        final int columns =
                            math.max(2, (box.maxWidth / 170).floor());
                        return GridView.builder(
                          padding: const .all(DVStudioStyle.space4),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: columns,
                            mainAxisSpacing: DVStudioStyle.space3,
                            crossAxisSpacing: DVStudioStyle.space3,
                            childAspectRatio: 0.82,
                          ),
                          itemCount: files.length +
                              ((all?.length ?? 0) < _total ? 1 : 0),
                          itemBuilder: (BuildContext context, int index) {
                            if (index == files.length) {
                              return Center(
                                child: DVStudioControl(
                                  key: const ValueKey<String>(
                                      'dv-studio-media-more'),
                                  label: 'Show more',
                                  enabled: true,
                                  onTap: () => unawaited(_load(more: true)),
                                ),
                              );
                            }
                            final DVStudioMediaItem file = files[index];
                            return _DVStudioMediaTile(
                              client: widget.client,
                              file: file,
                              selected: file.key == widget.selected,
                              onTap: () => widget.onChoose(file),
                            );
                          },
                        );
                      },
                    ),
        ),
      ],
    );
  }
}

class _DVStudioMediaTile extends StatefulWidget {
  const _DVStudioMediaTile({
    required this.client,
    required this.file,
    required this.selected,
    required this.onTap,
  });

  final DVStudioClient client;
  final DVStudioMediaItem file;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_DVStudioMediaTile> createState() => _DVStudioMediaTileState();
}

class _DVStudioMediaTileState extends State<_DVStudioMediaTile> {
  bool _focused = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final DVStudioMediaItem file = widget.file;
    final String label = file.alt == null || file.alt!.isEmpty
        ? 'Open ${file.name}'
        : 'Open ${file.name}: ${file.alt}';
    return DVStudioStyle.tooltip(
      label,
      Semantics(
        button: true,
        selected: widget.selected,
        label: label,
        excludeSemantics: true,
        child: FocusableActionDetector(
          onShowFocusHighlight: (bool on) => setState(() => _focused = on),
          onShowHoverHighlight: (bool on) => setState(() => _hovered = on),
          mouseCursor: SystemMouseCursors.click,
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                widget.onTap();
                return null;
              },
            ),
          },
          child: GestureDetector(
            key: ValueKey<String>('dv-studio-media-tile-${file.key}'),
            onTap: widget.onTap,
            child: Container(
              decoration: BoxDecoration(
                color: _hovered ? DVStudioStyle.hover : DVStudioStyle.surface,
                borderRadius: .circular(DVStudioStyle.radius),
                border: Border.all(
                  color: widget.selected || _focused
                      ? DVStudioStyle.accent
                      : DVStudioStyle.line,
                  width: widget.selected || _focused ? 2 : 1,
                ),
              ),
              clipBehavior: .antiAlias,
              child: Column(
                crossAxisAlignment: .stretch,
                children: <Widget>[
                  Expanded(
                    child: Container(
                      color: DVStudioStyle.canvas,
                      child: _DVStudioMediaPreview(
                          client: widget.client, file: file),
                    ),
                  ),
                  Padding(
                    padding: const .all(DVStudioStyle.space2),
                    child: Column(
                      crossAxisAlignment: .start,
                      children: <Widget>[
                        Text(
                          file.name,
                          maxLines: 1,
                          overflow: .ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: .w600,
                            color: DVStudioStyle.ink,
                          ),
                        ),
                        Text(
                          <String>[
                            if (file.sizeLabel.isNotEmpty) file.sizeLabel,
                            if (file.isImage &&
                                (file.alt == null || file.alt!.isEmpty))
                              'no alt text',
                          ].join(' · '),
                          maxLines: 1,
                          overflow: .ellipsis,
                          style: const TextStyle(
                              fontSize: 11, color: DVStudioStyle.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A file's preview: the picture itself, read through Studio's API so it
/// works wherever Studio does, or the glyph for its kind.
class _DVStudioMediaPreview extends StatefulWidget {
  const _DVStudioMediaPreview({
    required this.client,
    required this.file,
    this.fit = BoxFit.cover,
  });

  final DVStudioClient client;
  final DVStudioMediaItem file;
  final BoxFit fit;

  /// Pictures read already, newest last, at most 120 of them.
  static final Map<String, Uint8List> _cache = <String, Uint8List>{};

  /// Pictures larger than this are not fetched for a preview.
  static const int _largest = 4 * 1024 * 1024;

  @override
  State<_DVStudioMediaPreview> createState() => _DVStudioMediaPreviewState();
}

class _DVStudioMediaPreviewState extends State<_DVStudioMediaPreview> {
  Uint8List? _bytes;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _read();
  }

  void _read() {
    final DVStudioMediaItem file = widget.file;
    if (!file.isImage || (file.size ?? 0) > _DVStudioMediaPreview._largest) {
      return;
    }
    final String cacheKey = '${file.key}@${file.size}';
    final Uint8List? known = _DVStudioMediaPreview._cache[cacheKey];
    if (known != null) {
      _bytes = known;
      return;
    }
    unawaited(widget.client.mediaBytes(file.key).then((Uint8List bytes) {
      final Map<String, Uint8List> cache = _DVStudioMediaPreview._cache;
      if (cache.length >= 120) cache.remove(cache.keys.first);
      cache[cacheKey] = bytes;
      if (mounted) setState(() => _bytes = bytes);
    }, onError: (Object _) {
      if (mounted) setState(() => _failed = true);
    }));
  }

  @override
  Widget build(BuildContext context) {
    final Uint8List? bytes = _bytes;
    if (bytes != null && !_failed) {
      return Image.memory(
        bytes,
        fit: widget.fit,
        semanticLabel: widget.file.alt ?? widget.file.name,
        errorBuilder: (BuildContext _, Object _, StackTrace? _) => _glyph(),
      );
    }
    return _glyph();
  }

  Widget _glyph() {
    final String type = widget.file.contentType ?? '';
    final IconData icon = type.startsWith('image/')
        ? Icons.image_outlined
        : type.startsWith('video/')
            ? Icons.movie_outlined
            : type.startsWith('audio/')
                ? Icons.audiotrack_outlined
                : type == 'application/pdf'
                    ? Icons.picture_as_pdf_outlined
                    : Icons.insert_drive_file_outlined;
    return Center(child: Icon(icon, size: 32, color: DVStudioStyle.faint));
  }
}

/// One file: its preview, what is known about it, its alt text, its link and
/// the delete.
class _DVStudioMediaDetail extends StatefulWidget {
  const _DVStudioMediaDetail({
    super.key,
    required this.client,
    required this.fileKey,
    required this.onClose,
    required this.onChanged,
    required this.onDeleted,
  });

  final DVStudioClient client;
  final String fileKey;
  final VoidCallback onClose;
  final VoidCallback onChanged;
  final VoidCallback onDeleted;

  @override
  State<_DVStudioMediaDetail> createState() => _DVStudioMediaDetailState();
}

class _DVStudioMediaDetailState extends State<_DVStudioMediaDetail> {
  DVStudioMediaItem? _file;
  List<String> _usedOn = const <String>[];
  String? _error;
  String? _notice;
  String _alt = '';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final ({DVStudioMediaItem file, List<String> usedOn}) found =
          await widget.client.mediaFile(widget.fileKey);
      if (!mounted) return;
      setState(() {
        _file = found.file;
        _usedOn = found.usedOn;
        _alt = found.file.alt ?? '';
        _error = null;
      });
    } on Object catch (error) {
      if (mounted) {
        setState(() => _error =
            error is DVStudioRemoteError ? error.message : '$error');
      }
    }
  }

  Future<void> _saveAlt() async {
    setState(() {
      _saving = true;
      _notice = null;
    });
    try {
      final DVStudioMediaItem saved =
          await widget.client.describeMedia(widget.fileKey, _alt);
      if (!mounted) return;
      setState(() {
        _file = saved;
        _notice = 'Alt text saved.';
      });
      widget.onChanged();
    } on DVStudioRemoteError catch (error) {
      if (mounted) setState(() => _notice = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _copyLink(String link) async {
    final Uri absolute = Uri.base.resolve(link);
    await Clipboard.setData(ClipboardData(text: absolute.toString()));
    if (mounted) setState(() => _notice = 'Link copied: $absolute');
  }

  Future<void> _delete() async {
    final DVStudioMediaItem? file = _file;
    if (file == null) return;
    final bool? sure = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialog) => AlertDialog(
        title: DVText('Delete ${file.name}?'),
        content: DVBox.list(<Widget>[
          DVStudioStyle.body(_usedOn.isEmpty
              ? 'No page of this app uses it.'
              : 'It is used on ${_usedOn.join(', ')}. Those pages will show '
                  'a missing picture.'),
          DVStudioStyle.body('This cannot be undone.'),
        ], spacing: DVStudioStyle.space2, crossAlign: .start),
        actions: <Widget>[
          DVStudioControl(
            key: const ValueKey<String>('dv-studio-media-delete-cancel'),
            label: 'Keep it',
            enabled: true,
            onTap: () => Navigator.of(dialog).pop(false),
          ),
          DVStudioControl(
            key: const ValueKey<String>('dv-studio-media-delete-confirm'),
            label: 'Delete ${file.name}',
            primary: true,
            enabled: true,
            onTap: () => Navigator.of(dialog).pop(true),
          ),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await widget.client.deleteMedia(file.key, force: _usedOn.isNotEmpty);
      widget.onDeleted();
    } on DVStudioRemoteError catch (error) {
      if (mounted) setState(() => _notice = error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final DVStudioMediaItem? file = _file;
    return Container(
      color: DVStudioStyle.surface,
      child: Column(
        crossAxisAlignment: .stretch,
        children: <Widget>[
          DVStudioStyle.panelHeader(
            title: file?.name ?? widget.fileKey,
            actions: <Widget>[
              DVStudioIconButton(
                key: const ValueKey<String>('dv-studio-media-detail-close'),
                icon: Icons.close,
                tooltip: 'Close',
                onTap: widget.onClose,
              ),
            ],
          ),
          Expanded(
            child: file == null
                ? (_error == null
                    ? DVStudioStyle.placeholder('Loading…')
                    : DVStudioStyle.emptyState(
                        icon: Icons.help_outline,
                        title: 'This file is not here',
                        message: _error,
                      ))
                : ListView(
                    padding: const .all(DVStudioStyle.space4),
                    children: <Widget>[
                      if (file.isImage)
                        Container(
                          height: 200,
                          decoration: BoxDecoration(
                            color: DVStudioStyle.canvas,
                            borderRadius: .circular(DVStudioStyle.radius),
                          ),
                          clipBehavior: .antiAlias,
                          child: _DVStudioMediaPreview(
                            client: widget.client,
                            file: file,
                            fit: BoxFit.contain,
                          ),
                        ),
                      const SizedBox(height: DVStudioStyle.space3),
                      for (final (String label, String value)
                          in <(String, String)>[
                        ('Type', file.contentType ?? 'Unknown'),
                        if (file.size != null) ('Size', file.sizeLabel),
                        if (file.width != null && file.height != null)
                          ('Picture size', '${file.width} × ${file.height} pixels'),
                        if (file.uploadedAt != null)
                          ('Uploaded', file.uploadedAt!.replaceFirst('T', ' ').split('.').first),
                        if (file.uploadedBy != null) ('By', file.uploadedBy!),
                        ('Storage key', file.key),
                        (
                          'Used on',
                          _usedOn.isEmpty ? 'No page yet' : _usedOn.join(', ')
                        ),
                      ])
                        Padding(
                          padding: const .only(bottom: DVStudioStyle.space2),
                          child: Row(
                            crossAxisAlignment: .start,
                            children: <Widget>[
                              SizedBox(
                                width: 96,
                                child: DVStudioStyle.caption(label,
                                    color: DVStudioStyle.muted),
                              ),
                              Expanded(
                                child: SelectableText(
                                  value,
                                  style: const TextStyle(
                                      fontSize: 12, color: DVStudioStyle.ink),
                                ),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: DVStudioStyle.space3),
                      DVStudioStyle.overline('Alt text'),
                      const SizedBox(height: DVStudioStyle.space1),
                      DVStudioTextInput(
                        key: const ValueKey<String>('dv-studio-media-alt'),
                        value: _alt,
                        lines: 2,
                        semanticLabel: 'Alt text',
                        placeholder: 'What the picture shows, for somebody '
                            'who cannot see it',
                        onChanged: (String text) => _alt = text,
                      ),
                      const SizedBox(height: DVStudioStyle.space2),
                      Wrap(
                        spacing: DVStudioStyle.space2,
                        runSpacing: DVStudioStyle.space2,
                        children: <Widget>[
                          DVStudioControl(
                            key: const ValueKey<String>('dv-studio-media-alt-save'),
                            label: _saving ? 'Saving…' : 'Save alt text',
                            enabled: !_saving,
                            primary: true,
                            onTap: _saving ? null : () => unawaited(_saveAlt()),
                          ),
                          if (file.link != null)
                            DVStudioControl(
                              key: const ValueKey<String>('dv-studio-media-copy'),
                              label: 'Copy link',
                              icon: Icons.link,
                              enabled: true,
                              onTap: () => unawaited(_copyLink(file.link!)),
                            ),
                          DVStudioControl(
                            key: const ValueKey<String>('dv-studio-media-delete'),
                            label: 'Delete',
                            icon: Icons.delete_outline,
                            enabled: true,
                            onTap: () => unawaited(_delete()),
                          ),
                        ],
                      ),
                      if (file.link == null) ...<Widget>[
                        const SizedBox(height: DVStudioStyle.space2),
                        DVStudioStyle.caption(
                          'Not served publicly: it was put in storage by the '
                          "app's code, not uploaded here.",
                          color: DVStudioStyle.faint,
                        ),
                      ],
                      if (_notice != null) ...<Widget>[
                        const SizedBox(height: DVStudioStyle.space2),
                        DVStudioStyle.body(_notice!, color: DVStudioStyle.muted),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// Whether a text field named [name] holds a picture or a file by its
/// address -- `photo`, `coverImage`, `logoUrl`, `attachment` -- and so is
/// offered "Choose from Media" in the record form.
bool dvStudioFieldHoldsFile(String name) => RegExp(
      r'(image|photo|picture|avatar|logo|icon|banner|cover|thumbnail|file|'
      r'attachment|document|media|video|audio|src)',
      caseSensitive: false,
    ).hasMatch(name);

/// What choosing [file] from the Media library for [field] puts in a
/// record: its address, and its width and height in pixels -- read from the
/// file when it was uploaded -- in the record's own `<field>Width` and
/// `<field>Height`, else in `width` and `height`, when the record has those
/// as numbers. A file with no known size fills the address alone.
Map<String, Object?> dvStudioMediaPickValues(
  List<DVStudioField> fields,
  String field,
  DVStudioMediaItem file,
) {
  final Map<String, Object?> values = <String, Object?>{
    field: dvStudioMediaAddress(file),
  };
  final int? width = file.width;
  final int? height = file.height;
  if (width == null || height == null) return values;
  bool number(String name) => fields.any((DVStudioField f) =>
      f.name == name && f.baseType == 'int' && !f.sensitive);
  for (final (String w, String h) in <(String, String)>[
    ('${field}Width', '${field}Height'),
    ('width', 'height'),
  ]) {
    if (number(w) && number(h)) {
      values[w] = width;
      values[h] = height;
      break;
    }
  }
  return values;
}
