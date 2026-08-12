import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import 'grammar_engine.dart';

const _yellow = Color(0xFFFFC928);
const _ink = Color(0xFF171711);
const _canvas = Color(0xFFF8F7F2);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await windowManager.ensureInitialized();

  const options = WindowOptions(
    size: Size(1180, 760),
    minimumSize: Size(920, 640),
    center: true,
    backgroundColor: _canvas,
    title: 'Grammar Glow',
  );

  await windowManager.waitUntilReadyToShow(options, () async {
    await windowManager.setPreventClose(true);
    await windowManager.show();
    await windowManager.focus();
  });

  runApp(const GrammarGlowApp());
}

class GrammarGlowApp extends StatelessWidget {
  const GrammarGlowApp({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(
      seedColor: _yellow,
      brightness: Brightness.light,
      primary: _ink,
      secondary: _yellow,
      surface: Colors.white,
    );
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Grammar Glow',
      theme: ThemeData(
        colorScheme: scheme,
        scaffoldBackgroundColor: _canvas,
        useMaterial3: true,
        fontFamily: 'Segoe UI',
        textTheme: const TextTheme(
          displaySmall: TextStyle(
            fontWeight: FontWeight.w800,
            letterSpacing: -1,
          ),
          headlineSmall: TextStyle(fontWeight: FontWeight.w800),
          titleLarge: TextStyle(fontWeight: FontWeight.w700),
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            side: const BorderSide(color: Color(0xFFE9E7DE)),
            borderRadius: BorderRadius.circular(22),
          ),
        ),
      ),
      home: const GrammarHome(),
    );
  }
}

class GrammarHome extends StatefulWidget {
  const GrammarHome({super.key});

  @override
  State<GrammarHome> createState() => _GrammarHomeState();
}

class _GrammarHomeState extends State<GrammarHome>
    with WindowListener, TrayListener {
  static const _systemChannel = MethodChannel('grammar_glow/system');
  final _controller = TextEditingController(
    text:
        'hello! i dont think this this sentence is correct . It could of been better.',
  );
  final _engine = GrammarEngine();
  final _focusNode = FocusNode();
  Timer? _debounce;
  List<GrammarIssue> _issues = [];
  bool _enabled = true;
  bool _autoCorrect = false;
  bool _checking = false;
  bool _quitting = false;
  bool _externalSelection = false;
  int _selectedPage = 0;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    trayManager.addListener(this);
    _controller.addListener(_onTextChanged);
    _systemChannel.setMethodCallHandler(_handleSystemCall);
    _initialize();
  }

  Future<dynamic> _handleSystemCall(MethodCall call) async {
    if (call.method != 'selectionCaptured' || !_enabled) return;
    final clipboard = await Clipboard.getData(Clipboard.kTextPlain);
    final text = clipboard?.text;
    if (text == null || text.trim().isEmpty) {
      await _showWindow();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Select some editable text first, then press Ctrl + Alt + G.',
          ),
        ),
      );
      return;
    }
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    setState(() {
      _externalSelection = true;
      _selectedPage = 0;
    });
    _checkNow();
    await _showWindow();
  }

  Future<void> _initialize() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _enabled = prefs.getBool('checker_enabled') ?? true;
      _autoCorrect = prefs.getBool('auto_correct') ?? false;
    });
    await _configureTray();
    _checkNow();
  }

  Future<void> _configureTray() async {
    final executableDirectory = File(Platform.resolvedExecutable).parent.path;
    final icon =
        '$executableDirectory\\data\\flutter_assets\\windows\\runner\\resources\\app_icon.ico';
    await trayManager.setIcon(icon);
    await trayManager.setToolTip(
      'Grammar Glow — ${_enabled ? 'Protection on' : 'Paused'}',
    );
    await trayManager.setContextMenu(
      Menu(
        items: [
          MenuItem(key: 'open', label: 'Open Grammar Glow'),
          MenuItem(
            key: 'toggle',
            label: _enabled
                ? 'Pause grammar checking'
                : 'Enable grammar checking',
          ),
          MenuItem.separator(),
          MenuItem(key: 'quit', label: 'Quit completely'),
        ],
      ),
    );
  }

  void _onTextChanged() {
    _debounce?.cancel();
    if (!_enabled) return;
    setState(() => _checking = true);
    _debounce = Timer(const Duration(milliseconds: 420), _checkNow);
  }

  void _checkNow() {
    if (!mounted) return;
    if (!_enabled) {
      setState(() {
        _issues = [];
        _checking = false;
      });
      return;
    }
    var issues = _engine.check(_controller.text);
    if (_autoCorrect && issues.isNotEmpty) {
      final corrected = _engine.applyAll(_controller.text, issues);
      if (corrected != _controller.text) {
        _controller.value = TextEditingValue(
          text: corrected,
          selection: TextSelection.collapsed(offset: corrected.length),
        );
        issues = _engine.check(corrected);
      }
    }
    setState(() {
      _issues = issues;
      _checking = false;
    });
  }

  Future<void> _setEnabled(bool value) async {
    setState(() => _enabled = value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('checker_enabled', value);
    await _configureTray();
    _checkNow();
  }

  Future<void> _setAutoCorrect(bool value) async {
    setState(() => _autoCorrect = value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('auto_correct', value);
    if (value) _checkNow();
  }

  void _applyIssue(GrammarIssue issue) {
    final updated = _engine.applyIssue(_controller.text, issue);
    _controller.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(
        offset: (issue.start + issue.replacement.length).clamp(
          0,
          updated.length,
        ),
      ),
    );
    _checkNow();
    _focusNode.requestFocus();
  }

  void _applyAll() {
    final updated = _engine.applyAll(_controller.text, _issues);
    _controller.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: updated.length),
    );
    _checkNow();
  }

  Future<void> _replaceInOriginalApp() async {
    var corrected = _controller.text;
    if (_issues.isNotEmpty) {
      corrected = _engine.applyAll(corrected, _issues);
      _controller.value = TextEditingValue(
        text: corrected,
        selection: TextSelection.collapsed(offset: corrected.length),
      );
      _checkNow();
    }
    await Clipboard.setData(ClipboardData(text: corrected));
    final pasted =
        await _systemChannel.invokeMethod<bool>('pasteToTarget') ?? false;
    if (!mounted) return;
    if (pasted) {
      setState(() => _externalSelection = false);
      await _hideToTray();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('The original application is no longer available.'),
        ),
      );
    }
  }

  Future<void> _showWindow() async {
    await windowManager.setSkipTaskbar(false);
    await windowManager.show();
    await windowManager.focus();
  }

  Future<void> _hideToTray() async {
    await windowManager.setSkipTaskbar(true);
    await windowManager.hide();
  }

  Future<void> _quit() async {
    _quitting = true;
    await trayManager.destroy();
    await windowManager.setPreventClose(false);
    await windowManager.close();
  }

  @override
  void onWindowClose() {
    if (_quitting) return;
    _hideToTray();
  }

  @override
  void onTrayIconMouseDown() => _showWindow();

  @override
  void onTrayIconRightMouseDown() => trayManager.popUpContextMenu();

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    switch (menuItem.key) {
      case 'open':
        _showWindow();
      case 'toggle':
        _setEnabled(!_enabled);
      case 'quit':
        _quit();
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focusNode.dispose();
    _systemChannel.setMethodCallHandler(null);
    trayManager.removeListener(this);
    windowManager.removeListener(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Row(
        children: [
          _Sidebar(
            selected: _selectedPage,
            enabled: _enabled,
            onSelect: (value) => setState(() => _selectedPage = value),
            onEnabled: _setEnabled,
          ),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 260),
              child: _selectedPage == 0 ? _buildEditor() : _buildSettings(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEditor() {
    final words = RegExp(r"\b[\w']+\b").allMatches(_controller.text).length;
    return Padding(
      key: const ValueKey('editor'),
      padding: const EdgeInsets.fromLTRB(34, 28, 34, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Write with confidence',
                      style: TextStyle(
                        fontSize: 31,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Clear, polished writing — checked as you type.',
                      style: TextStyle(color: Color(0xFF747269), fontSize: 15),
                    ),
                  ],
                ),
              ),
              _StatusPill(enabled: _enabled, checking: _checking),
            ],
          ),
          const SizedBox(height: 24),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: _externalSelection
                ? Container(
                    key: const ValueKey('external'),
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFED9A),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.open_in_new_rounded, size: 20),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Text captured from another app. Review the fixes, then send it back.',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  )
                : const SizedBox.shrink(key: ValueKey('internal')),
          ),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 7,
                  child: Card(
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(22, 14, 14, 10),
                          child: Row(
                            children: [
                              Text(
                                '$words words',
                                style: const TextStyle(
                                  color: Color(0xFF77746B),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const Spacer(),
                              IconButton(
                                tooltip: 'Clear text',
                                onPressed: _controller.clear,
                                icon: const Icon(Icons.delete_outline_rounded),
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1, color: Color(0xFFECEAE2)),
                        Expanded(
                          child: TextField(
                            controller: _controller,
                            focusNode: _focusNode,
                            enabled: _enabled,
                            maxLines: null,
                            expands: true,
                            textAlignVertical: TextAlignVertical.top,
                            style: const TextStyle(
                              fontSize: 18,
                              height: 1.7,
                              color: _ink,
                            ),
                            decoration: InputDecoration(
                              hintText: _enabled
                                  ? 'Start typing or paste your text here…'
                                  : 'Grammar checking is paused. Turn it on to continue.',
                              hintStyle: const TextStyle(
                                color: Color(0xFFAAA79E),
                              ),
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.all(24),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 18),
                SizedBox(width: 320, child: _buildSuggestions()),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSuggestions() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: _yellow,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(Icons.auto_awesome_rounded, size: 19),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Suggestions',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                ),
                if (_issues.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF2C2),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '${_issues.length}',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: !_enabled
                    ? const _EmptyState(
                        icon: Icons.pause_circle_outline_rounded,
                        title: 'Checker paused',
                        subtitle: 'Turn protection on when you’re ready.',
                      )
                    : _issues.isEmpty
                    ? const _EmptyState(
                        icon: Icons.check_circle_rounded,
                        title: 'Looking good!',
                        subtitle: 'No local grammar issues found.',
                      )
                    : ListView.separated(
                        key: ValueKey(_issues.length),
                        itemCount: _issues.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final issue = _issues[index];
                          return _SuggestionCard(
                            issue: issue,
                            source: _controller.text,
                            onApply: () => _applyIssue(issue),
                          );
                        },
                      ),
              ),
            ),
            if (_issues.length > 1) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _applyAll,
                  style: FilledButton.styleFrom(
                    backgroundColor: _ink,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                  ),
                  icon: const Icon(Icons.done_all_rounded, size: 19),
                  label: const Text('Apply all fixes'),
                ),
              ),
            ],
            if (_externalSelection) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _replaceInOriginalApp,
                  style: FilledButton.styleFrom(
                    backgroundColor: _yellow,
                    foregroundColor: _ink,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                  ),
                  icon: const Icon(Icons.keyboard_return_rounded, size: 19),
                  label: Text(
                    _issues.isEmpty
                        ? 'Return to original app'
                        : 'Fix & replace selected text',
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSettings() {
    return SingleChildScrollView(
      key: const ValueKey('settings'),
      padding: const EdgeInsets.fromLTRB(34, 32, 34, 32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Preferences',
              style: TextStyle(
                fontSize: 31,
                fontWeight: FontWeight.w800,
                letterSpacing: -1,
              ),
            ),
            const SizedBox(height: 5),
            const Text(
              'Make Grammar Glow work the way you do.',
              style: TextStyle(color: Color(0xFF747269), fontSize: 15),
            ),
            const SizedBox(height: 26),
            Card(
              child: Column(
                children: [
                  _SettingTile(
                    icon: Icons.shield_outlined,
                    title: 'Live grammar checking',
                    subtitle: 'Analyze your writing while you type.',
                    value: _enabled,
                    onChanged: _setEnabled,
                  ),
                  const Divider(
                    height: 1,
                    indent: 72,
                    color: Color(0xFFECEAE2),
                  ),
                  _SettingTile(
                    icon: Icons.auto_fix_high_rounded,
                    title: 'Apply safe fixes automatically',
                    subtitle:
                        'Correct supported mistakes after you pause typing.',
                    value: _autoCorrect,
                    onChanged: _enabled ? _setAutoCorrect : null,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF2B5),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded),
                  SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      'In Word, Telegram, a browser, or another app: select the text and press Ctrl + Alt + G. Review the suggestions, then choose “Fix & replace selected text.” Closing this window keeps Grammar Glow in the notification area.',
                      style: TextStyle(
                        height: 1.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.selected,
    required this.enabled,
    required this.onSelect,
    required this.onEnabled,
  });

  final int selected;
  final bool enabled;
  final ValueChanged<int> onSelect;
  final ValueChanged<bool> onEnabled;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 238,
      color: _ink,
      padding: const EdgeInsets.fromLTRB(18, 24, 18, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              _Logo(),
              SizedBox(width: 12),
              Text(
                'Grammar\nGlow',
                style: TextStyle(
                  color: Colors.white,
                  height: .95,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 38),
          _NavButton(
            icon: Icons.edit_note_rounded,
            label: 'Editor',
            selected: selected == 0,
            onTap: () => onSelect(0),
          ),
          const SizedBox(height: 8),
          _NavButton(
            icon: Icons.tune_rounded,
            label: 'Preferences',
            selected: selected == 1,
            onTap: () => onSelect(1),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.all(13),
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .06),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CHECK ANY APP',
                  style: TextStyle(
                    color: _yellow,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                  ),
                ),
                SizedBox(height: 7),
                Text(
                  'Select text, then press',
                  style: TextStyle(color: Color(0xFFAAA99F), fontSize: 12),
                ),
                SizedBox(height: 3),
                Text(
                  'Ctrl  +  Alt  +  G',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: enabled
                  ? const Color(0xFF2B2A21)
                  : const Color(0xFF24241F),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: enabled
                    ? _yellow.withValues(alpha: .35)
                    : Colors.white12,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: enabled ? _yellow : Colors.grey,
                        shape: BoxShape.circle,
                        boxShadow: enabled
                            ? [
                                BoxShadow(
                                  color: _yellow.withValues(alpha: .55),
                                  blurRadius: 8,
                                ),
                              ]
                            : null,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        enabled ? 'Protection is on' : 'Protection paused',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Switch(
                      value: enabled,
                      onChanged: onEnabled,
                      activeThumbColor: _yellow,
                      activeTrackColor: const Color(0xFF6C5B14),
                    ),
                  ],
                ),
                Text(
                  enabled ? 'Checking as you type' : 'No text is analyzed',
                  style: const TextStyle(
                    color: Color(0xFFAAA99F),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  const _Logo();

  @override
  Widget build(BuildContext context) => Container(
    width: 46,
    height: 46,
    decoration: BoxDecoration(
      color: _yellow,
      borderRadius: BorderRadius.circular(14),
    ),
    child: const Icon(Icons.spellcheck_rounded, color: _ink, size: 27),
  );
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 200),
    decoration: BoxDecoration(
      color: selected ? _yellow : Colors.transparent,
      borderRadius: BorderRadius.circular(14),
    ),
    child: ListTile(
      onTap: onTap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      leading: Icon(icon, color: selected ? _ink : const Color(0xFFBEBDB4)),
      title: Text(
        label,
        style: TextStyle(
          color: selected ? _ink : const Color(0xFFE7E5DC),
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.enabled, required this.checking});
  final bool enabled;
  final bool checking;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 220),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
    decoration: BoxDecoration(
      color: enabled ? const Color(0xFFFFED9A) : const Color(0xFFE8E7E2),
      borderRadius: BorderRadius.circular(30),
    ),
    child: Row(
      children: [
        if (checking)
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2, color: _ink),
          )
        else
          Icon(enabled ? Icons.bolt_rounded : Icons.pause_rounded, size: 18),
        const SizedBox(width: 7),
        Text(
          checking
              ? 'Checking…'
              : enabled
              ? 'Live'
              : 'Paused',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ],
    ),
  );
}

class _SuggestionCard extends StatelessWidget {
  const _SuggestionCard({
    required this.issue,
    required this.source,
    required this.onApply,
  });
  final GrammarIssue issue;
  final String source;
  final VoidCallback onApply;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(13),
    decoration: BoxDecoration(
      color: const Color(0xFFFAF9F5),
      borderRadius: BorderRadius.circular(15),
      border: Border.all(color: const Color(0xFFEAE7DD)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          issue.message,
          style: const TextStyle(
            fontSize: 12.5,
            color: Color(0xFF67655D),
            height: 1.35,
          ),
        ),
        const SizedBox(height: 9),
        Row(
          children: [
            Flexible(
              child: Text(
                issue.matchedText(source),
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  decoration: TextDecoration.lineThrough,
                  color: Color(0xFFB33B32),
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 7),
              child: Icon(
                Icons.arrow_forward_rounded,
                size: 15,
                color: Color(0xFF8B887F),
              ),
            ),
            Flexible(
              child: Text(
                issue.replacement,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            const Spacer(),
            IconButton.filled(
              tooltip: 'Apply suggestion',
              onPressed: onApply,
              style: IconButton.styleFrom(
                backgroundColor: _yellow,
                foregroundColor: _ink,
                minimumSize: const Size(34, 34),
                padding: EdgeInsets.zero,
              ),
              icon: const Icon(Icons.check_rounded, size: 18),
            ),
          ],
        ),
      ],
    ),
  );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
  });
  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 50, color: const Color(0xFFD3B334)),
        const SizedBox(height: 12),
        Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
        ),
        const SizedBox(height: 5),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Color(0xFF858279), height: 1.4),
        ),
      ],
    ),
  );
}

class _SettingTile extends StatelessWidget {
  const _SettingTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
    child: Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: const Color(0xFFFFF0AE),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, size: 21),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: const TextStyle(color: Color(0xFF858279), fontSize: 13),
              ),
            ],
          ),
        ),
        Switch(
          value: value,
          onChanged: onChanged,
          activeThumbColor: _yellow,
          activeTrackColor: const Color(0xFF695A17),
        ),
      ],
    ),
  );
}
