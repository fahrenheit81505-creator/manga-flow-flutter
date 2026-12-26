import 'package:material_ui/material_ui.dart';
import '../models/app_settings.dart';
import '../services/id_util.dart';
import '../state/app_controller.dart';

class SettingsScreen extends StatefulWidget {
  final AppController controller;

  const SettingsScreen({super.key, required this.controller});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late TextEditingController _proxyController;
  late TextEditingController _uaController;
  late TextEditingController _keywordsController;
  bool _testingProxy = false;
  String? _proxyTestMessage;

  @override
  void initState() {
    super.initState();
    final s = widget.controller.settings;
    _proxyController = TextEditingController(text: s.proxyTemplate);
    _uaController = TextEditingController(text: s.customUserAgent);
    _keywordsController =
        TextEditingController(text: s.blockedKeywords.join(', '));
  }

  @override
  void dispose() {
    _proxyController.dispose();
    _uaController.dispose();
    _keywordsController.dispose();
    super.dispose();
  }

  Future<void> _update(AppSettings next) async {
    await widget.controller.updateSettings(next);
  }

  Future<void> _testProxy() async {
    setState(() {
      _testingProxy = true;
      _proxyTestMessage = null;
    });
    final message = await widget.controller.httpClient.testProxyConnection(
      settings: widget.controller.settings
          .copyWith(proxyTemplate: _proxyController.text.trim()),
      testUrl: 'https://example.com/test.jpg',
    );
    if (!mounted) return;
    setState(() {
      _testingProxy = false;
      _proxyTestMessage = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final s = widget.controller.settings;
        final cs = Theme.of(context).colorScheme;

        return Scaffold(
          appBar: AppBar(title: const Text('閱讀與抓取設定')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
            children: [
              const _SectionHeader(title: '閱讀體驗'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '預設閱讀模式',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: ReadingMode.values.map((m) {
                          return ChoiceChip(
                            label: Text(m.label),
                            selected: s.defaultReadingMode == m,
                            onSelected: (_) =>
                                _update(s.copyWith(defaultReadingMode: m)),
                          );
                        }).toList(),
                      ),
                      const Divider(height: 24),
                      const Text(
                        '閱讀器背景色',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: ReaderBackground.values.map((bg) {
                          return ChoiceChip(
                            label: Text(bg.label),
                            selected: s.readerBackground == bg,
                            onSelected: (_) =>
                                _update(s.copyWith(readerBackground: bg)),
                          );
                        }).toList(),
                      ),
                      const Divider(height: 24),
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              '向後預載頁數',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                          Text(
                            '${s.prefetchAheadCount} 頁',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: cs.primary,
                            ),
                          ),
                        ],
                      ),
                      Slider(
                        value: s.prefetchAheadCount.toDouble(),
                        min: 1,
                        max: 8,
                        divisions: 7,
                        label: '${s.prefetchAheadCount} 頁',
                        onChanged: (v) =>
                            _update(s.copyWith(prefetchAheadCount: v.round())),
                      ),
                      const Divider(height: 16),
                      const Text(
                        '外觀主題',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      SegmentedButton<ThemeMode>(
                        segments: const [
                          ButtonSegment(
                            value: ThemeMode.system,
                            label: Text('系統'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.light,
                            label: Text('淺色'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.dark,
                            label: Text('深色'),
                          ),
                        ],
                        selected: {s.themeMode},
                        onSelectionChanged: (set) =>
                            _update(s.copyWith(themeMode: set.first)),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const _SectionHeader(title: '防盜鏈與代理轉發'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('自動帶入來源頁 Referer'),
                        subtitle: const Text('原生請求附帶 Referer 與 Origin，解決多數防盜鏈'),
                        value: s.sendRefererHeader,
                        onChanged: (v) =>
                            _update(s.copyWith(sendRefererHeader: v)),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('失敗時自動改以無 Referer 重試'),
                        value: s.fallbackWithoutReferer,
                        onChanged: (v) =>
                            _update(s.copyWith(fallbackWithoutReferer: v)),
                      ),
                      const Divider(height: 16),
                      const Text(
                        'User-Agent 預設',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: UserAgentPreset.values.map((preset) {
                          return ChoiceChip(
                            label: Text(preset.label),
                            selected: s.userAgentPreset == preset,
                            onSelected: (_) =>
                                _update(s.copyWith(userAgentPreset: preset)),
                          );
                        }).toList(),
                      ),
                      if (s.userAgentPreset == UserAgentPreset.custom) ...[
                        const SizedBox(height: 10),
                        TextField(
                          controller: _uaController,
                          decoration: const InputDecoration(
                            labelText: '自訂 User-Agent',
                            hintText: 'Mozilla/5.0 …',
                          ),
                          onChanged: (v) =>
                              _update(s.copyWith(customUserAgent: v)),
                        ),
                      ],
                      const Divider(height: 24),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('優先透過自訂代理伺服器轉發圖片'),
                        subtitle: const Text('適用於嚴格 CDN / 跨區限制環境'),
                        value: s.enableProxy,
                        onChanged: (v) => _update(s.copyWith(enableProxy: v)),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('直連失敗時改用備援代理'),
                        value: s.fallbackToProxy,
                        onChanged: (v) =>
                            _update(s.copyWith(fallbackToProxy: v)),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _proxyController,
                        keyboardType: TextInputType.url,
                        decoration: const InputDecoration(
                          labelText: '代理 URL 範本',
                          hintText:
                              'https://your-proxy.example/?url={url}&referer={referer}',
                          helperText:
                              '支援佔位符：{url}、{encodedUrl}、{referer}',
                        ),
                        onChanged: (v) => _update(s.copyWith(proxyTemplate: v)),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: _testingProxy ? null : _testProxy,
                        icon: _testingProxy
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.network_check, size: 18),
                        label: const Text('測試代理連線'),
                      ),
                      if (_proxyTestMessage != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          _proxyTestMessage!,
                          style: TextStyle(
                            fontSize: 12,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const _SectionHeader(title: '圖片過濾規則'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              '最小寬高提示門檻',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                          Text(
                            '${s.minImageDimension} px',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: cs.primary,
                            ),
                          ),
                        ],
                      ),
                      Slider(
                        value: s.minImageDimension.toDouble(),
                        min: 0,
                        max: 600,
                        divisions: 12,
                        label: '${s.minImageDimension} px',
                        onChanged: (v) =>
                            _update(s.copyWith(minImageDimension: v.round())),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('自動排除 GIF 與 SVG'),
                        subtitle: const Text('減少動態廣告圖與圖示干擾'),
                        value: s.excludeGifAndSvg,
                        onChanged: (v) =>
                            _update(s.copyWith(excludeGifAndSvg: v)),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _keywordsController,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: '過濾關鍵字（以逗號分隔）',
                          hintText: 'logo, icon, avatar, ads',
                        ),
                        onChanged: (v) {
                          final list = v
                              .split(',')
                              .map((e) => e.trim())
                              .where((e) => e.isNotEmpty)
                              .toList();
                          _update(s.copyWith(blockedKeywords: list));
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const _SectionHeader(title: '離線空間與快取管理'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.cached),
                      title: const Text('圖片暫存快取'),
                      subtitle: Text(
                        IdUtil.formatBytes(widget.controller.diskCacheBytes),
                      ),
                      trailing: TextButton(
                        onPressed: () async {
                          await widget.controller.clearImageCache();
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('已清除圖片暫存快取')),
                          );
                        },
                        child: const Text('清除'),
                      ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.folder_zip_outlined),
                      title: const Text('離線章節與匯出 CBZ'),
                      subtitle: Text(
                        IdUtil.formatBytes(widget.controller.offlineBytes),
                      ),
                      trailing: TextButton(
                        onPressed: () async {
                          await widget.controller.clearCbzExports();
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('已清理 CBZ 匯出暫存檔')),
                          );
                        },
                        child: const Text('清匯出檔'),
                      ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.auto_stories_outlined),
                      title: const Text('重新載入內建示範漫畫'),
                      subtitle: const Text('《星港信差》離線示範 2 話'),
                      trailing: TextButton(
                        onPressed: () async {
                          await widget.controller.restoreDemoComic();
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('已恢復內建示範漫畫至書架')),
                          );
                        },
                        child: const Text('恢復'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
