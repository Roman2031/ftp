// ─────────────────────────────────────────────────────────────────────────────
// FTP Browser · main.dart
//
// A pixel-perfect Flutter FTP/HTTP server browser.
// • Android / iOS  → full WebView experience + Android TV D-pad navigation.
// • Web / Desktop  → beautiful landing page with "Open in Browser" buttons.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

// ── Server endpoints ──────────────────────────────────────────────────────────

const _kFtpUrl = 'http://10.16.100.244/';
const _kTvUrl  = 'http://10.10.10.10/';

// ── Design tokens ─────────────────────────────────────────────────────────────

const _kBg    = Color(0xFF06060E); // scaffold background
const _kSurf  = Color(0xFF0A0817); // appbar / primary surfaces
const _kSurf2 = Color(0xFF100D1E); // cards, dialogs
const _kPurp  = Color(0xFF7C3AED); // brand purple
const _kGlow  = Color(0x807C3AED); // focus glow

// ── Platform gate ─────────────────────────────────────────────────────────────
// WebView is only available on Android and iOS. Web and desktop get the
// informational landing page with direct browser links.

bool get _isNative =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
     defaultTargetPlatform == TargetPlatform.iOS);

// ─────────────────────────────────────────────────────────────────────────────
// Android TV D-pad Navigation JavaScript
//
// Injected on every [onPageFinished]. Exposes window.__tvNav.{move,select}.
// Calls TvChannel.postMessage('atTop') when the user D-pads Up past the first
// link, signalling Flutter to move keyboard focus back to the AppBar.
// ─────────────────────────────────────────────────────────────────────────────

const _kTvScript = r"""
(function(){
  if(window.__tvNav)return;
  var s=document.createElement('style');
  s.textContent='.__tvF{outline:3px solid #7C3AED!important;outline-offset:3px!important;background:rgba(124,58,237,.15)!important;border-radius:4px!important;box-shadow:0 0 16px rgba(124,58,237,.6)!important;transition:outline .1s,background .1s,box-shadow .1s!important}';
  (document.head||document.documentElement).appendChild(s);
  
  var idx=-1;
  
  function ls(){
    return Array.from(document.querySelectorAll('a[href], button, input, select, textarea, [tabindex]:not([tabindex="-1"])'))
      .filter(function(e){
        var r=e.getBoundingClientRect();
        var style = window.getComputedStyle(e);
        return (r.width>0||r.height>0) && style.visibility!=='hidden' && style.display!=='none';
      });
  }
  
  function clr(){ls().forEach(function(e){e.classList.remove('__tvF')})}
  
  function setFoc(i, a){
    if(i<0) i=0; 
    if(i>=a.length) i=a.length-1;
    clr();
    idx=i;
    var el = a[idx];
    el.classList.add('__tvF');
    el.scrollIntoView({block:'nearest',behavior:'smooth'});
  }
  
  function findNext(dir, a) {
    var cx, cy;
    if (idx < 0 || idx >= a.length) {
      if (dir === 'down') { cx = window.innerWidth/2; cy = 0; }
      else if (dir === 'up') { cx = window.innerWidth/2; cy = window.innerHeight; }
      else if (dir === 'right') { cx = 0; cy = window.innerHeight/2; }
      else if (dir === 'left') { cx = window.innerWidth; cy = window.innerHeight/2; }
    } else {
      var curr = a[idx].getBoundingClientRect();
      cx = curr.left + curr.width/2;
      cy = curr.top + curr.height/2;
    }
    
    var best = -1;
    var bestDist = Infinity;
    var maxDy = window.innerHeight * 0.85;
    var maxDx = window.innerWidth * 0.85;
    
    for (var i = 0; i < a.length; i++) {
      if (i === idx) continue;
      var target = a[i].getBoundingClientRect();
      var tx = target.left + target.width/2;
      var ty = target.top + target.height/2;
      var dx = tx - cx;
      var dy = ty - cy;
      
      var valid = false;
      var dist = 0;
      
      if (dir === 'down' && dy > 0 && dy < maxDy) {
        valid = true; dist = dy + Math.abs(dx) * 4;
      } else if (dir === 'up' && dy < 0 && -dy < maxDy) {
        valid = true; dist = -dy + Math.abs(dx) * 4;
      } else if (dir === 'right' && dx > 0 && Math.abs(dx) < maxDx) {
        valid = true; dist = dx + Math.abs(dy) * 4;
      } else if (dir === 'left' && dx < 0 && Math.abs(dx) < maxDx) {
        valid = true; dist = -dx + Math.abs(dy) * 4;
      }
      
      if (valid && dist < bestDist) {
        bestDist = dist; best = i;
      }
    }
    return best;
  }

  window.__tvNav={
    move:function(d){
      var a=ls();
      var amount = window.innerHeight * 0.4;
      
      var maxScrollY = Math.max(0, document.documentElement.scrollHeight - window.innerHeight);
      var maxScrollX = Math.max(0, document.documentElement.scrollWidth - window.innerWidth);
      var canScrollDown = window.scrollY < maxScrollY - 2;
      var canScrollUp = window.scrollY > 2;
      var canScrollRight = window.scrollX < maxScrollX - 2;
      var canScrollLeft = window.scrollX > 2;

      var nextIdx = findNext(d, a);
      
      if (nextIdx !== -1) {
        setFoc(nextIdx, a);
      } else {
        if (d === 'down' && canScrollDown) window.scrollBy({top: amount, behavior: 'smooth'});
        else if (d === 'up') {
          if (canScrollUp) window.scrollBy({top: -amount, behavior: 'smooth'});
          else { clr(); idx = -1; if(window.TvChannel) TvChannel.postMessage('atTop'); }
        } 
        else if (d === 'right' && canScrollRight) window.scrollBy({left: amount, behavior: 'smooth'});
        else if (d === 'left' && canScrollLeft) window.scrollBy({left: -amount, behavior: 'smooth'});
      }
    },
    select:function(){
      var a=ls();
      if(idx>=0&&idx<a.length){
        var el = a[idx];
        if (el.tagName === 'INPUT' || el.tagName === 'TEXTAREA' || el.tagName === 'SELECT') {
          el.focus();
        } else {
          el.click();
        }
      }
    },
    reset:function(){clr();idx=-1}
  };
  
  document.addEventListener('focus', function(e) {
    var tag = e.target ? e.target.tagName : '';
    if (tag === 'INPUT' || tag === 'TEXTAREA' || tag === 'SELECT') {
      if(window.TvChannel) TvChannel.postMessage('input:true');
    }
  }, true);
  document.addEventListener('blur', function(e) {
    if(window.TvChannel) TvChannel.postMessage('input:false');
  }, true);
})();
""";

// ─────────────────────────────────────────────────────────────────────────────
// Entry point
// ─────────────────────────────────────────────────────────────────────────────

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Transparent status bar + matching nav bar on Android.
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: _kBg,
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  runApp(const FtpBrowserApp());
}

// ─────────────────────────────────────────────────────────────────────────────
// Root app
// ─────────────────────────────────────────────────────────────────────────────

class FtpBrowserApp extends StatelessWidget {
  const FtpBrowserApp({super.key});

  @override
  Widget build(BuildContext context) {
    final base = ThemeData.dark(useMaterial3: true);
    final cs = ColorScheme.fromSeed(
      seedColor: _kPurp,
      brightness: Brightness.dark,
    ).copyWith(surface: _kSurf);

    final theme = base.copyWith(
      colorScheme: cs,
      scaffoldBackgroundColor: _kBg,
      // Apply Inter to every text widget automatically.
      textTheme: GoogleFonts.interTextTheme(base.textTheme),
      appBarTheme: const AppBarTheme(
        backgroundColor: _kSurf,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: SystemUiOverlayStyle.light,
      ),
    );

    return MaterialApp(
      title: 'FTP Browser',
      debugShowCheckedModeBanner: false,
      theme: theme,
      darkTheme: theme,
      themeMode: ThemeMode.dark,
      home: _isNative ? const _WebViewPage() : const _WebLanding(),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TvFocusButton
//
// Platform-agnostic interactive widget.
// • Mobile / touch  → tap via GestureDetector.
// • TV remote       → D-pad focus ring (purple glow) + Enter/Select/Space key.
// ─────────────────────────────────────────────────────────────────────────────

class TvFocusButton extends StatefulWidget {
  const TvFocusButton({
    super.key,
    required this.child,
    required this.onPressed,
    this.focusNode,
    this.autofocus = false,
    this.tooltip,
    this.padding = const EdgeInsets.all(10),
    this.borderRadius = 8.0,
    /// Tint background even without focus (pill / filled-style buttons).
    this.filledBg = false,
  });

  final Widget child;
  final VoidCallback onPressed;
  final FocusNode? focusNode;
  final bool autofocus;
  final String? tooltip;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final bool filledBg;

  @override
  State<TvFocusButton> createState() => _TvFocusButtonState();
}

class _TvFocusButtonState extends State<TvFocusButton> {
  bool _focused = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    Widget body = AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      padding: widget.padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(widget.borderRadius),
        border: Border.all(
          color: _focused ? _kPurp : Colors.transparent,
          width: 2.5,
        ),
        boxShadow: _focused
            ? [const BoxShadow(color: _kGlow, blurRadius: 14, spreadRadius: 1)]
            : null,
        color: _focused
            ? _kPurp.withValues(alpha: 0.18)
            : widget.filledBg
                ? _kPurp.withValues(alpha: 0.12)
                : Colors.transparent,
      ),
      child: AnimatedScale(
        scale: _focused ? 1.08 : (_pressed ? 0.92 : 1.0),
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );

    if (widget.tooltip != null) {
      body = Tooltip(message: widget.tooltip!, child: body);
    }

    return Focus(
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      onFocusChange: (v) { if (mounted) setState(() => _focused = v); },
      onKeyEvent: (_, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        final k = event.logicalKey;
        if (k == LogicalKeyboardKey.enter ||
            k == LogicalKeyboardKey.select ||
            k == LogicalKeyboardKey.numpadEnter ||
            k == LogicalKeyboardKey.space) {
          widget.onPressed();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: GestureDetector(
        onTapDown: (_) { if (mounted) setState(() => _pressed = true); },
        onTapUp:   (_) { if (mounted) setState(() => _pressed = false); },
        onTapCancel: () { if (mounted) setState(() => _pressed = false); },
        onTap: widget.onPressed,
        behavior: HitTestBehavior.opaque,
        child: body,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// WebView Page  (Android · iOS · Android TV)
// ─────────────────────────────────────────────────────────────────────────────

class _WebViewPage extends StatefulWidget {
  const _WebViewPage();

  @override
  State<_WebViewPage> createState() => _WebViewPageState();
}

class _WebViewPageState extends State<_WebViewPage> {
  late final WebViewController _ctrl;

  // ── State ────────────────────────────────────────────────────────────────
  bool   _loading  = true;
  bool   _hasError = false;
  String _errMsg   = '';
  String _errUrl   = '';
  int    _progress = 0;
  String _url      = _kFtpUrl;
  bool   _canBack  = false;
  bool   _isInputFocused = false;

  // ── Focus nodes — AppBar actions ─────────────────────────────────────────
  final _fnBack    = FocusNode(debugLabel: 'ab_back');
  final _fnRefresh = FocusNode(debugLabel: 'ab_refresh');
  final _fnHome    = FocusNode(debugLabel: 'ab_home');
  final _fnTv      = FocusNode(debugLabel: 'ab_tv');

  // ── Focus nodes — Error screen ────────────────────────────────────────────
  final _fnErrBack  = FocusNode(debugLabel: 'err_back');
  final _fnErrRetry = FocusNode(debugLabel: 'err_retry');
  final _fnErrHome  = FocusNode(debugLabel: 'err_home');

  // ── Focus node — WebView body (intercepts D-pad → JS) ─────────────────────
  final _fnWv = FocusNode(debugLabel: 'webview');

  @override
  void initState() {
    super.initState();
    _initWebView();
  }

  @override
  void dispose() {
    for (final f in [
      _fnBack, _fnRefresh, _fnHome, _fnTv,
      _fnErrBack, _fnErrRetry, _fnErrHome, _fnWv,
    ]) {
      f.dispose();
    }
    super.dispose();
  }

  // ── WebView initialisation ────────────────────────────────────────────────

  void _initWebView() {
    _ctrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(_kBg)
      // Bidirectional JS ↔ Flutter channel registered before loadRequest.
      ..addJavaScriptChannel(
        'TvChannel',
        onMessageReceived: (msg) {
          // JS reached the top of its link list — move focus to AppBar.
          if (msg.message == 'atTop') {
            (_canBack ? _fnBack : _fnRefresh).requestFocus();
          } else if (msg.message == 'input:true') {
            setState(() => _isInputFocused = true);
          } else if (msg.message == 'input:false') {
            setState(() => _isInputFocused = false);
          }
        },
      )
      ..setNavigationDelegate(NavigationDelegate(
        onPageStarted: (url) =>
            setState(() { _loading = true; _hasError = false; _url = url; }),
        onProgress: (p) => setState(() => _progress = p),
        onPageFinished: (url) async {
          final back = await _ctrl.canGoBack();
          if (!mounted) return;
          setState(() { _loading = false; _url = url; _canBack = back; });
          // Re-inject D-pad script on every navigation.
          _ctrl.runJavaScript(_kTvScript);
        },
        onWebResourceError: (err) {
          // Only surface failures of the main frame — ignore sub-resource errors.
          if (err.isForMainFrame != false) {
            setState(() {
              _loading = false; _hasError = true;
              _errMsg = err.description; _errUrl = _url;
            });
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) (_canBack ? _fnErrBack : _fnErrRetry).requestFocus();
            });
          }
        },
        // HTTP 4xx/5xx: let the WebView render the response page as-is.
        onHttpError: (e) =>
            debugPrint('[HTTP] ${e.response?.statusCode} ${e.request?.uri}'),
        onNavigationRequest: (_) => NavigationDecision.navigate,
      ))
      ..loadRequest(Uri.parse(_kFtpUrl));
  }

  // ── JS helpers ────────────────────────────────────────────────────────────

  void _wvMove(String d) =>
      _ctrl.runJavaScript("if(window.__tvNav)window.__tvNav.move('$d')");
  void _wvSelect() =>
      _ctrl.runJavaScript('if(window.__tvNav)window.__tvNav.select()');

  // ── Navigation actions ────────────────────────────────────────────────────

  void _back() {
    setState(() { _hasError = false; _loading = true; });
    _ctrl.goBack();
  }

  void _refresh() {
    setState(() { _loading = true; _hasError = false; });
    _ctrl.reload();
  }

  void _goHome() => _navigate(_kFtpUrl);
  void _goTv()   => _navigate(_kTvUrl);

  void _navigate(String url) {
    setState(() { _loading = true; _hasError = false; });
    _ctrl.loadRequest(Uri.parse(url));
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return PopScope(
      // Allow system back-pop only when WebView has no history.
      canPop: !_canBack,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _canBack) _back();
      },
      child: FocusTraversalGroup(
        // Reading-order for Tab; arrow-key traversal is geometry-based.
        policy: ReadingOrderTraversalPolicy(),
        child: Scaffold(
          backgroundColor: _kBg,
          appBar: _buildAppBar(cs),
          body: _buildBody(cs),
        ),
      ),
    );
  }

  // ── AppBar ────────────────────────────────────────────────────────────────

  PreferredSizeWidget _buildAppBar(ColorScheme cs) {
    return AppBar(
      backgroundColor: _kSurf,
      toolbarHeight: 60,
      automaticallyImplyLeading: false,
      titleSpacing: 0,
      // Bottom border accent line
      flexibleSpace: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: _kPurp.withValues(alpha: 0.20), width: 1),
          ),
        ),
      ),
      title: Padding(
        padding: const EdgeInsets.only(left: 16),
        child: Row(children: [
          _AppIconBadge(primary: cs.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'FTP Browser',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 2),
                _UrlLine(url: _url, primary: cs.primary, muted: cs.onSurfaceVariant),
              ],
            ),
          ),
        ]),
      ),
      bottom: _loading
          ? PreferredSize(
              preferredSize: const Size.fromHeight(2),
              child: LinearProgressIndicator(
                value: _progress / 100,
                backgroundColor: Colors.transparent,
                color: cs.primary,
                minHeight: 2,
              ),
            )
          : null,
      actions: _buildActions(cs),
    );
  }

  List<Widget> _buildActions(ColorScheme cs) {
    const iconPad = EdgeInsets.symmetric(horizontal: 10, vertical: 10);
    return [
      // Back — shown only when WebView has history.
      if (_canBack)
        TvFocusButton(
          focusNode: _fnBack,
          tooltip: 'Back',
          padding: iconPad,
          onPressed: _back,
          child: const Icon(Icons.arrow_back_ios_new_rounded, size: 16, color: Colors.white),
        ),

      // Refresh / Loading indicator.
      TvFocusButton(
        focusNode: _fnRefresh,
        autofocus: true,
        tooltip: _loading ? 'Loading…' : 'Refresh',
        padding: iconPad,
        onPressed: _refresh,
        child: _loading
            ? SizedBox(
                width: 16, height: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: cs.primary),
              )
            : const Icon(Icons.refresh_rounded, size: 18, color: Colors.white),
      ),

      // Home.
      TvFocusButton(
        focusNode: _fnHome,
        tooltip: 'FTP Root',
        padding: iconPad,
        onPressed: _goHome,
        child: const Icon(Icons.home_rounded, size: 18, color: Colors.white),
      ),

      // TV server switch pill.
      Padding(
        padding: const EdgeInsets.only(left: 4, right: 12, top: 10, bottom: 10),
        child: TvFocusButton(
          focusNode: _fnTv,
          tooltip: 'TV Server',
          filledBg: true,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          onPressed: _goTv,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.tv_rounded, size: 13, color: cs.primary),
            const SizedBox(width: 5),
            Text(
              'TV',
              style: GoogleFonts.inter(
                fontSize: 11, fontWeight: FontWeight.w800,
                color: cs.primary, height: 1,
              ),
            ),
          ]),
        ),
      ),
    ];
  }

  // ── Body ─────────────────────────────────────────────────────────────────

  Widget _buildBody(ColorScheme cs) {
    return Stack(children: [
      _hasError ? _buildErrorView(cs) : _buildWebView(),
      // Subtle 1 px gradient top accent.
      Positioned(
        top: 0, left: 0, right: 0,
        child: Container(
          height: 1,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [cs.primary.withValues(alpha: 0.50), Colors.transparent],
            ),
          ),
        ),
      ),
    ]);
  }

  // ── WebView with TV D-pad focus wrapper ───────────────────────────────────

  Widget _buildWebView() {
    return Focus(
      focusNode: _fnWv,
      onKeyEvent: (_, event) {
        // If native input is focused, let WebView natively handle text navigation.
        if (_isInputFocused) return KeyEventResult.ignored;

        // Handle both key-down and key-repeat (held D-pad).
        if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
          return KeyEventResult.ignored;
        }
        final k = event.logicalKey;
        if (k == LogicalKeyboardKey.arrowDown)  { _wvMove('down');  return KeyEventResult.handled; }
        if (k == LogicalKeyboardKey.arrowUp)    { _wvMove('up');    return KeyEventResult.handled; }
        if (k == LogicalKeyboardKey.arrowLeft)  { _wvMove('left');  return KeyEventResult.handled; }
        if (k == LogicalKeyboardKey.arrowRight) { _wvMove('right'); return KeyEventResult.handled; }
        if (k == LogicalKeyboardKey.enter ||
            k == LogicalKeyboardKey.select ||
            k == LogicalKeyboardKey.numpadEnter) {
          _wvSelect();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: WebViewWidget(controller: _ctrl),
    );
  }

  // ── Error screen ──────────────────────────────────────────────────────────

  Widget _buildErrorView(ColorScheme cs) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: _kSurf2,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _kPurp.withValues(alpha: 0.12), width: 1),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.45),
                  blurRadius: 40,
                  offset: const Offset(0, 16),
                ),
              ],
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              // Bounce-in error icon.
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.0, end: 1.0),
                duration: const Duration(milliseconds: 600),
                curve: Curves.elasticOut,
                builder: (_, v, child) => Transform.scale(scale: v, child: child),
                child: Container(
                  width: 72, height: 72,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: cs.error.withValues(alpha: 0.12),
                    border: Border.all(color: cs.error.withValues(alpha: 0.25), width: 1.5),
                  ),
                  child: Icon(Icons.signal_wifi_off_rounded, size: 32, color: cs.error),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Connection Failed',
                style: GoogleFonts.inter(
                  fontSize: 18, fontWeight: FontWeight.w700, color: Colors.white,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _errUrl.isNotEmpty ? _errUrl : _kFtpUrl,
                style: GoogleFonts.inter(
                  fontSize: 11, fontWeight: FontWeight.w600,
                  color: _kPurp.withValues(alpha: 0.85),
                ),
                textAlign: TextAlign.center,
                maxLines: 2, overflow: TextOverflow.ellipsis,
              ),
              if (_errMsg.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  _errMsg,
                  style: GoogleFonts.inter(
                    fontSize: 12, color: cs.onSurfaceVariant, height: 1.55,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 3, overflow: TextOverflow.ellipsis,
                ),
              ],
              const SizedBox(height: 24),
              Wrap(
                spacing: 8, runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  if (_canBack)
                    TvFocusButton(
                      focusNode: _fnErrBack,
                      onPressed: () {
                        setState(() { _hasError = false; _loading = true; });
                        _ctrl.goBack();
                      },
                      child: _ErrBtnLabel(Icons.arrow_back_rounded, 'Go Back'),
                    ),
                  TvFocusButton(
                    focusNode: _fnErrRetry,
                    onPressed: () {
                      setState(() { _loading = true; _hasError = false; });
                      _ctrl.reload();
                    },
                    child: _ErrBtnLabel(Icons.refresh_rounded, 'Retry'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TvFocusButton(
                focusNode: _fnErrHome,
                onPressed: () {
                  setState(() { _loading = true; _hasError = false; });
                  _ctrl.loadRequest(Uri.parse(_kFtpUrl));
                },
                child: _ErrBtnLabel(Icons.home_rounded, 'FTP Root'),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}


// ─────────────────────────────────────────────────────────────────────────────
// Small reusable widgets (AppBar helpers)
// ─────────────────────────────────────────────────────────────────────────────

/// Square icon badge used in the AppBar title.
class _AppIconBadge extends StatelessWidget {
  const _AppIconBadge({required this.primary});
  final Color primary;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 34, height: 34,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: [_kPurp.withValues(alpha: 0.40), _kPurp.withValues(alpha: 0.16)],
        ),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: _kPurp.withValues(alpha: 0.30), width: 1),
      ),
      child: Icon(Icons.storage_rounded, color: primary, size: 17),
    );
  }
}

/// Coloured URL breadcrumb: host in primary, path in muted.
class _UrlLine extends StatelessWidget {
  const _UrlLine({required this.url, required this.primary, required this.muted});
  final String url;
  final Color primary;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    try {
      final uri = Uri.parse(url);
      return RichText(
        overflow: TextOverflow.ellipsis,
        text: TextSpan(
          style: GoogleFonts.inter(fontSize: 11, height: 1.2),
          children: [
            TextSpan(
              text: uri.host,
              style: TextStyle(
                color: primary.withValues(alpha: 0.90),
                fontWeight: FontWeight.w600,
              ),
            ),
            TextSpan(
              text: uri.path.isEmpty ? '/' : uri.path,
              style: TextStyle(color: muted),
            ),
          ],
        ),
      );
    } catch (_) {
      return Text(url,
          style: GoogleFonts.inter(fontSize: 11, color: muted),
          overflow: TextOverflow.ellipsis);
    }
  }
}

/// Icon + label row used inside error-screen TvFocusButton children.
class _ErrBtnLabel extends StatelessWidget {
  const _ErrBtnLabel(this.icon, this.label);
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 15, color: Colors.white),
      const SizedBox(width: 6),
      Text(label,
          style: GoogleFonts.inter(
              fontSize: 13, fontWeight: FontWeight.w500, color: Colors.white)),
    ]);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Web / Desktop Landing Page
//
// Shown on web builds and desktop (macOS, Windows, Linux) where WebView is
// unavailable. Offers direct "Open in Browser" links for each server.
// ─────────────────────────────────────────────────────────────────────────────

class _WebLanding extends StatelessWidget {
  const _WebLanding();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final wide = MediaQuery.sizeOf(context).width >= 640;

    return Scaffold(
      backgroundColor: _kBg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: wide ? 48 : 24,
              vertical: 48,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // App logo
                  Container(
                    width: 72, height: 72,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft, end: Alignment.bottomRight,
                        colors: [_kPurp, Color(0xFF5B21B6)],
                      ),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: _kPurp.withValues(alpha: 0.40),
                          blurRadius: 28, offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: const Icon(Icons.storage_rounded, size: 36, color: Colors.white),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'FTP Browser',
                    style: GoogleFonts.inter(
                      fontSize: 28, fontWeight: FontWeight.w800, color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Browse your local-network file servers',
                    style: GoogleFonts.inter(fontSize: 14, color: cs.onSurfaceVariant),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 36),

                  // Server cards — side-by-side on wide, stacked on narrow.
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _ServerCard(
                            name: 'FTP Server',
                            url: _kFtpUrl,
                            icon: Icons.dns_rounded,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _ServerCard(
                            name: 'TV Server',
                            url: _kTvUrl,
                            icon: Icons.tv_rounded,
                          ),
                        ),
                      ],
                    )
                  else
                    Column(children: [
                      _ServerCard(name: 'FTP Server', url: _kFtpUrl, icon: Icons.dns_rounded),
                      const SizedBox(height: 12),
                      _ServerCard(name: 'TV Server',  url: _kTvUrl,  icon: Icons.tv_rounded),
                    ]),

                  const SizedBox(height: 28),

                  // Info note
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(
                      color: _kPurp.withValues(alpha: 0.07),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _kPurp.withValues(alpha: 0.14), width: 1),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: Icon(Icons.info_outline_rounded,
                              size: 15, color: cs.primary.withValues(alpha: 0.65)),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'For full folder navigation and Android TV remote control, '
                            'use the Android or iOS app.',
                            style: GoogleFonts.inter(
                              fontSize: 12, color: cs.onSurfaceVariant, height: 1.55,
                            ),
                          ),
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

/// Interactive server card on the web landing page.
class _ServerCard extends StatefulWidget {
  const _ServerCard({
    required this.name,
    required this.url,
    required this.icon,
  });

  final String name;
  final String url;
  final IconData icon;

  @override
  State<_ServerCard> createState() => _ServerCardState();
}

class _ServerCardState extends State<_ServerCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit:  (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: _open,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: _hovered ? _kPurp.withValues(alpha: 0.10) : _kSurf2,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: _hovered
                  ? _kPurp.withValues(alpha: 0.42)
                  : Colors.white.withValues(alpha: 0.06),
              width: 1,
            ),
            boxShadow: _hovered
                ? [
                    BoxShadow(
                      color: _kPurp.withValues(alpha: 0.12),
                      blurRadius: 20,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Card header row
              Row(children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: _kPurp.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(widget.icon, color: cs.primary, size: 18),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    widget.name,
                    style: GoogleFonts.inter(
                      fontSize: 15, fontWeight: FontWeight.w600, color: Colors.white,
                    ),
                  ),
                ),
                Icon(Icons.arrow_forward_ios_rounded,
                    size: 13, color: cs.onSurfaceVariant),
              ]),
              const SizedBox(height: 14),

              // URL chip
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.28),
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(
                      color: Colors.white.withValues(alpha: 0.04), width: 1),
                ),
                child: Row(children: [
                  Container(
                    width: 6, height: 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _kPurp.withValues(alpha: 0.60),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.url,
                      style: GoogleFonts.inter(
                        fontSize: 11, fontWeight: FontWeight.w500,
                        color: cs.primary.withValues(alpha: 0.85),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ]),
              ),
              const SizedBox(height: 14),

              // Open button
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _open,
                  style: FilledButton.styleFrom(
                    backgroundColor: cs.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                    textStyle: GoogleFonts.inter(
                        fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  icon: const Icon(Icons.open_in_new_rounded, size: 14),
                  label: const Text('Open in Browser'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _open() async {
    final uri = Uri.parse(widget.url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}
