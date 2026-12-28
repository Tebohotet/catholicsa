import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme/app_theme.dart';
import '../widgets/app_page_header.dart';

/// Reusable in-app PDF viewer - replaces the old pattern of handing every
/// PDF link off to url_launcher (which opened the browser's/device's own
/// native PDF viewer, taking the person fully out of the app). Used for
/// hymn source PDFs, the Hymns admin "View original PDF" button, and the
/// donation/marketplace "View Proof (PDF)" buttons - see hymns_screen.dart,
/// hymns_admin_section.dart and admin_panel_screen.dart.
///
/// Still has one url_launcher fallback: if Syncfusion's own renderer fails
/// to load the document (a genuinely corrupt file, an expired/misconfigured
/// Storage URL, or a format quirk it can't parse), [_error] offers a
/// "Open externally instead" button rather than leaving the person stuck
/// looking at a dead screen with no way to see the PDF at all.
class PdfViewerScreen extends StatefulWidget {
  final String url;
  final String title;
  // 2026-12-28, project owner's own report + screenshot (a hymn's own
  // name used as this screen's whole header title, wrapping across 4
  // lines and pushing the header's own icons down with it) - this screen
  // is shared by several different callers (hymn sheet music, the Hymns
  // admin "View original PDF" button, donation/marketplace proof-of-
  // payment scans - see this file's own class doc comment), each handing
  // it whatever that ONE file is actually called, which is exactly the
  // long/unpredictable text a header title shouldn't be. Null (the
  // default) keeps every existing caller's look exactly as it was -
  // [title] alone, as this header's own title. Set (currently just
  // Hymns, see hymns_screen.dart) instead puts the CALLER's own short,
  // fixed page name here, with [title] moved down to AppPageHeader's own
  // [detail] line instead, free to wrap as far as it needs to.
  final String? contextTitle;
  final String? contextSubtitle;
  const PdfViewerScreen({super.key, required this.url, required this.title, this.contextTitle, this.contextSubtitle});

  @override
  State<PdfViewerScreen> createState() => _PdfViewerScreenState();
}

class _PdfViewerScreenState extends State<PdfViewerScreen> {
  final _controller = PdfViewerController();
  String? _error;
  bool _ready = false;
  Uint8List? _bytes;
  // Full screen (2026-12-23, project owner's own ask: "just reading a pdf
  // full screen") - this screen has no CenteredContent to un-cap (it's
  // already edge-to-edge), so here "full screen" means hiding the header
  // bar itself for maximum reading space instead. Deliberately local,
  // un-persisted state - always starts false (normal) each time this
  // screen opens. A small faded reopen circle (same convention as
  // DeveloperDebugOverlay's own collapse button) is the only way back
  // once the header's hidden, since the header is where the toggle
  // itself normally lives.
  bool _fullScreen = false;

  // Project owner's own ask, 2026-11-28, right after confirming the PDF
  // itself finally renders: "Just not resizable." Pinch-to-zoom already
  // works on a touch screen, but this app's primary live deployment is
  // Flutter Web and there was no on-screen affordance at all for a mouse/
  // trackpad user - no visible way to zoom without already knowing
  // Syncfusion's Ctrl+scroll shortcut. These two buttons drive the same
  // PdfViewerController.zoomLevel a pinch gesture would, just explicitly,
  // and _zoom tracks it so the buttons can disable themselves at the
  // viewer's own min/max (1.0/_maxZoom below) instead of doing nothing
  // silently past that point.
  static const _minZoom = 1.0;
  static const _maxZoom = 4.0;
  static const _zoomStep = 0.25;
  double _zoom = _minZoom;

  void _setZoom(double z) {
    final clamped = z.clamp(_minZoom, _maxZoom);
    _controller.zoomLevel = clamped;
    setState(() => _zoom = clamped);
  }

  // Some content (the bulk-imported hymn source PDFs in particular)
  // stores a direct public GCS object URL
  // (https://storage.googleapis.com/<bucket>/<path>) instead of a
  // proper Firebase Storage download URL. Confirmed live, 2026-11-28,
  // after the project owner's own CORS fix still left every PDF
  // showing "Couldn't display this PDF here": a plain or positive-range
  // fetch of that raw GCS URL works fine, but a suffix byte-range
  // request ("bytes=-1024", i.e. "the last 1024 bytes") fails CORS
  // preflight outright - and that's exactly the kind of request a PDF
  // reader makes first, to read the file's trailer/xref table from the
  // end before it knows how to fetch the rest. Firebase Storage's own
  // `/v0/b/<bucket>/o/<path>?alt=media` endpoint was tested the same
  // way and handles that same suffix range correctly. Rewriting to that
  // form here, right before handing the URL to the PDF viewer, fixes
  // every link already stored this way with no Firestore data
  // migration needed - and costs nothing for a URL that's already in
  // the normal form.
  static final _rawGcsUrl = RegExp(r'^https://storage\.googleapis\.com/([^/]+)/(.+)$');

  String _playableUrl(String url) {
    final match = _rawGcsUrl.firstMatch(url);
    if (match == null) return url;
    final bucket = match.group(1)!;
    final path = match.group(2)!;
    return 'https://firebasestorage.googleapis.com/v0/b/$bucket/o/${Uri.encodeComponent(path)}?alt=media';
  }

  Future<void> _openExternally() async {
    final uri = Uri.parse(_playableUrl(widget.url));
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not open "${widget.title}".')));
    }
  }

  @override
  void initState() {
    super.initState();
    _loadBytes();
  }

  // Confirmed live, 2026-11-28, after the two URL/CORS fixes above still
  // left every PDF showing "Couldn't display this PDF here" with no
  // console error at all: the browser's own network requests to the
  // (by then correctly rewritten) URL were succeeding - no CORS error,
  // right headers, right status codes - yet `SfPdfViewer.network()`
  // still failed to render, silently. That matches Syncfusion's own
  // published guidance for exactly this combination (Flutter Web + a
  // Firebase Storage URL): their own "How to load a PDF from Firebase
  // Storage" KB article doesn't use `.network()` at all for web - it
  // fetches the bytes itself and renders with `SfPdfViewer.memory()`
  // instead. Doing the same thing here: a plain `http.get` (no range
  // requests at all, sidestepping whatever `.network()`'s own internal
  // streaming does differently) followed by `.memory()`. These are small
  // files (hymn sheet music, donation/marketplace proof-of-payment
  // scans) so holding the whole thing in memory costs nothing.
  Future<void> _loadBytes() async {
    try {
      final res = await http.get(Uri.parse(_playableUrl(widget.url)));
      if (res.statusCode != 200) {
        throw Exception('Server returned HTTP ${res.statusCode}');
      }
      if (mounted) setState(() => _bytes = res.bodyBytes);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!_fullScreen)
                  AppPageHeader(
                    title: widget.contextTitle ?? widget.title,
                    subtitle: widget.contextTitle != null ? (widget.contextSubtitle ?? 'Hymn sheet music.') : 'Hymn sheet music.',
                    detail: widget.contextTitle != null ? widget.title : null,
                    actions: [
                      if (_ready) ...[
                        IconButton(
                          tooltip: 'Zoom out',
                          icon: const Icon(Icons.remove_circle_outline, color: Colors.white, size: 20),
                          onPressed: _zoom <= _minZoom ? null : () => _setZoom(_zoom - _zoomStep),
                        ),
                        IconButton(
                          tooltip: 'Zoom in',
                          icon: const Icon(Icons.add_circle_outline, color: Colors.white, size: 20),
                          onPressed: _zoom >= _maxZoom ? null : () => _setZoom(_zoom + _zoomStep),
                        ),
                      ],
                      IconButton(
                        tooltip: 'Open externally',
                        icon: const Icon(Icons.open_in_new, color: Colors.white, size: 20),
                        onPressed: _openExternally,
                      ),
                      FullScreenToggleButton(
                        isFullScreen: _fullScreen,
                        onToggle: () => setState(() => _fullScreen = !_fullScreen),
                      ),
                    ],
                  ),
                Expanded(
                  child: _error != null
                      ? _buildError()
                      : _bytes == null
                          ? const Center(child: CircularProgressIndicator())
                          : Stack(
                              children: [
                                SfPdfViewer.memory(
                                  _bytes!,
                                  controller: _controller,
                                  maxZoomLevel: _maxZoom,
                                  onDocumentLoaded: (_) {
                                    if (mounted) setState(() => _ready = true);
                                  },
                                  onDocumentLoadFailed: (details) {
                                    if (mounted) setState(() => _error = details.description);
                                  },
                                  onZoomLevelChanged: (details) {
                                    if (mounted) setState(() => _zoom = details.newZoomLevel);
                                  },
                                ),
                                if (!_ready) const Center(child: CircularProgressIndicator()),
                              ],
                            ),
                ),
              ],
            ),
            // Only way back once the header (and its own toggle button)
            // is hidden - same small-faded-circle convention as
            // DeveloperDebugOverlay's own collapse/reopen button.
            if (_fullScreen)
              Positioned(
                top: 8,
                right: 8,
                child: Material(
                  color: Colors.black.withValues(alpha: 0.35),
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => setState(() => _fullScreen = false),
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(Icons.fullscreen_exit, color: Colors.white, size: 20),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 48, color: Colors.black45),
            const SizedBox(height: 12),
            const Text("Couldn't display this PDF here.", style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(_error ?? '', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: Colors.black54)),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: AppColors.stone, side: const BorderSide(color: AppColors.stone)),
              onPressed: _openExternally,
              icon: const Icon(Icons.open_in_new, size: 16),
              label: const Text('Open externally instead'),
            ),
          ],
        ),
      ),
    );
  }
}
