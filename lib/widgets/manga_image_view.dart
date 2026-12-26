import 'dart:io';
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import '../state/app_controller.dart';

class MangaImageView extends StatefulWidget {
  final AppController controller;
  final String imageUrl;
  final String referer;
  final String? localPath;
  final BoxFit fit;
  final double? width;
  final double? height;
  final bool showRetryButton;
  final bool compactPlaceholder;

  const MangaImageView({
    super.key,
    required this.controller,
    required this.imageUrl,
    required this.referer,
    this.localPath,
    this.fit = BoxFit.contain,
    this.width,
    this.height,
    this.showRetryButton = true,
    this.compactPlaceholder = false,
  });

  @override
  State<MangaImageView> createState() => _MangaImageViewState();
}

class _MangaImageViewState extends State<MangaImageView> {
  Uint8List? _bytes;
  String? _error;
  bool _loading = false;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant MangaImageView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl ||
        oldWidget.localPath != widget.localPath ||
        oldWidget.referer != widget.referer) {
      _load();
    }
  }

  Future<void> _load({bool forceRefresh = false}) async {
    final gen = ++_loadGeneration;
    if (!forceRefresh) {
      final mem = widget.controller.imageCache.getFromMemory(
        widget.imageUrl,
        referer: widget.referer,
      );
      if (mem != null && (widget.localPath == null || widget.localPath!.isEmpty)) {
        setState(() {
          _bytes = mem;
          _error = null;
          _loading = false;
        });
        return;
      }
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      if (widget.localPath != null &&
          widget.localPath!.isNotEmpty &&
          !forceRefresh) {
        final f = File(widget.localPath!);
        if (await f.exists()) {
          final fileBytes = await f.readAsBytes();
          if (!mounted || gen != _loadGeneration) return;
          setState(() {
            _bytes = fileBytes;
            _loading = false;
            _error = null;
          });
          return;
        }
      }

      if (widget.imageUrl.trim().isEmpty) {
        if (!mounted || gen != _loadGeneration) return;
        setState(() {
          _bytes = null;
          _loading = false;
          _error = '無圖片網址';
        });
        return;
      }

      final bytes = await widget.controller.imageCache.loadImageBytes(
        imageUrl: widget.imageUrl,
        referer: widget.referer,
        settings: widget.controller.settings,
        localPath: widget.localPath,
        forceRefresh: forceRefresh,
      );

      if (!mounted || gen != _loadGeneration) return;
      setState(() {
        _bytes = bytes;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted || gen != _loadGeneration) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_bytes != null && _bytes!.isNotEmpty) {
      return Image.memory(
        _bytes!,
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        gaplessPlayback: true,
        errorBuilder: (context, error, stack) => _buildError(context, '圖片解碼失敗'),
      );
    }

    if (_loading) {
      return Container(
        width: widget.width,
        height: widget.height ?? (widget.compactPlaceholder ? 120 : 280),
        color: Theme.of(context)
            .colorScheme
            .surfaceContainerHighest
            .withValues(alpha: 0.35),
        alignment: Alignment.center,
        child: widget.compactPlaceholder
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(strokeWidth: 2.5),
                  SizedBox(height: 10),
                  Text('載入圖片中…', style: TextStyle(fontSize: 12)),
                ],
              ),
      );
    }

    return _buildError(context, _error ?? '無法載入圖片');
  }

  Widget _buildError(BuildContext context, String message) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: widget.width,
      height: widget.height ?? (widget.compactPlaceholder ? 120 : 220),
      color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
      padding: const EdgeInsets.all(12),
      alignment: Alignment.center,
      child: widget.compactPlaceholder
          ? Icon(Icons.broken_image_outlined, color: cs.onSurfaceVariant)
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.broken_image_outlined,
                    size: 32, color: cs.onSurfaceVariant),
                const SizedBox(height: 8),
                Text(
                  message,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                ),
                if (widget.showRetryButton) ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () => _load(forceRefresh: true),
                    icon: const Icon(Icons.refresh, size: 16),
                    label: const Text('重試抓圖'),
                  ),
                ],
              ],
            ),
    );
  }
}
