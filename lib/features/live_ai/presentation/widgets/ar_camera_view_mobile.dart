/// Mobile implementation of ARCameraView using native ARKit/ARCore via platform channels.
/// Provides real AR with plane detection, wall tracking, and spatial measurement.
library;

import 'dart:async';
import 'dart:io' show File;
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:grazia_stones/shared/widgets/luxury_toast.dart';
import 'package:flutter/material.dart' hide Colors;
import 'package:flutter/services.dart' show rootBundle, HapticFeedback, SystemUiOverlayStyle;
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:go_router/go_router.dart';
import 'package:grazia_stones/core/services/ar_native_channel.dart';
import 'package:grazia_stones/core/services/room_analysis_service.dart';
import 'package:grazia_stones/shared/widgets/smart_stone_image.dart';

import 'package:flutter/material.dart' as material;

class ARCameraView extends StatefulWidget {
  const ARCameraView({
    super.key,
    this.onReady,
    this.onError,
    this.stoneImagePath,
    this.opacity = 0.72,
    this.scale = 1.0,
    this.position = Offset.zero,
    this.rotation = 0.0,
    this.measureOnly = false,
  });

  /// Measure-only mode never shows the sample-room demo: without an AR camera
  /// it reports [onError] and renders an honest "no camera" panel instead.
  final bool measureOnly;
  final VoidCallback? onReady;
  final VoidCallback? onError;
  final String? stoneImagePath;
  final double opacity;
  final double scale;
  final Offset position;
  final double rotation;

  // Static control API - delegates to native channel
  static final _controller = StreamController<_ARUpdate>.broadcast();

  /// Real-world height (m) of the current texture photo, from the catalogue PDFs.
  static double? _patchHeightM;
  static bool _seamCut = false;
  static double _trimFraction = 0.08;

  /// 'erase' / 'restore' while the user fixes the cut edges by hand; null = taps place the design.
  static final ValueNotifier<String?> brushMode = ValueNotifier<String?>(null);

  /// Non-null while the user marks the two ends of a measured length for "Set true size".
  static final ValueNotifier<List<Offset>?> calibrationTaps = ValueNotifier<List<Offset>?>(null);

  static void updateStone(
    String? assetPath,
    double opacity, {
    double? patchHeightM,
    bool seamCut = false,
    double trimFraction = 0.08,
  }) {
    _patchHeightM = patchHeightM;
    _seamCut = seamCut;
    _trimFraction = trimFraction;
    _controller.add(_ARUpdate(stone: assetPath, opacity: opacity));
    if (assetPath != null) {
      _loadAndSendTexture(assetPath, opacity);
    }
  }

  // The selection path, the widget update and the controller stream all ask for the same texture; one download
  // per selection, and a slow download for a stone the user already swiped past must not land on the wall.
  static String? _wantedTexture;
  static String? _sentTexture;

  static Future<void> _loadAndSendTexture(
    String assetPath,
    double opacity,
  ) async {
    if (assetPath == _wantedTexture && _sentTexture == assetPath) return;
    if (assetPath == _wantedTexture && _sentTexture != assetPath && _loading) return;
    _wantedTexture = assetPath;
    _loading = true;
    try {
      Uint8List bytes;
      if (assetPath.startsWith('http://') || assetPath.startsWith('https://')) {
        bytes = await (await _downloadCached(assetPath)).readAsBytes();
      } else {
        final ByteData data = await rootBundle.load(assetPath);
        bytes = data.buffer.asUint8List();
      }
      if (assetPath != _wantedTexture) return; // superseded while downloading
      await ARNativeChannel.setTexture(bytes, patchHeightM: _patchHeightM, seamCut: _seamCut, trimFraction: _trimFraction);
      _sentTexture = assetPath;
      if (textureError.value == assetPath) textureError.value = null;
    } catch (e) {
      debugPrint('[ARCameraView] Failed to load texture: $e');
      // Used to fail silently and leave the wall blank; the screen now offers a retry.
      if (assetPath == _wantedTexture) textureError.value = assetPath;
    } finally {
      if (assetPath == _wantedTexture) _loading = false;
    }
  }

  static bool _loading = false;

  /// The design whose texture could not be loaded (null = fine). Live AR shows a retry for it.
  static final ValueNotifier<String?> textureError = ValueNotifier(null);

  /// Cached download (swiping back, or reopening AR, no longer re-downloads), one retry for a flaky mobile network.
  static Future<File> _downloadCached(String url) async {
    for (var attempt = 0;; attempt++) {
      try {
        return await DefaultCacheManager().getSingleFile(url).timeout(const Duration(seconds: 20));
      } catch (_) {
        if (attempt >= 1) rethrow;
        await Future<void>.delayed(const Duration(seconds: 1));
      }
    }
  }

  static void updateOpacity(double opacity) {
    _controller.add(_ARUpdate(opacity: opacity));
  }

  static void updateScale(double scale) {
    _controller.add(_ARUpdate(scale: scale));
  }

  static void updatePosition(Offset position) {
    _controller.add(_ARUpdate(position: position));
  }

  static void updateRotation(double rotation) {
    _controller.add(_ARUpdate(rotation: rotation));
  }

  static Future<void> setWallClipping(bool enabled) => ARNativeChannel.setWallClipping(enabled);
  static Future<void> setApproximateDistance(double meters) => ARNativeChannel.setApproximateDistance(meters);

  static void showWallBoundary(bool show) {
    _controller.add(_ARUpdate(showBoundary: show));
  }

  static void startRecording() {
    // TODO: Implement native recording
  }

  static void stopRecording() {
    // TODO: Implement native recording
  }

  static Map<String, Offset>? getWallCorners() => null;

  static void setManualCorner(String name, Offset value) {}
  static void clearManualCorners() {}

  static Future<String?> renderStaticVisualization(
    String roomImageDataUrl,
    String textureDataUrl,
    double opacity,
  ) async => null;

  // Enhanced API - delegates to native
  static Future<List<Map<String, dynamic>>?> getWalls() async {
    return await ARNativeChannel.getWalls();
  }

  static Future<Map<String, String>> captureSnapshot() =>
      ARNativeChannel.captureSnapshot();

  static Future<void> selectWall(String wallId) async {
    await ARNativeChannel.selectWall(wallId);
  }

  static Future<void> startCalibration({String unit = 'ft'}) async {
    await ARNativeChannel.startCalibration(unit: unit);
  }

  static Future<bool> finishCalibration(double realLength) async {
    return await ARNativeChannel.finishCalibration(realLength);
  }

  static Future<Map<String, dynamic>?> getCalibration() async {
    return await ARNativeChannel.getCalibration();
  }

  static Future<double?> measureDistance(Offset p1, Offset p2) async {
    return await ARNativeChannel.measureDistance(p1, p2);
  }

  static Future<Map<String, dynamic>?> calculateTileQuantity({
    required double tileWidth,
    required double tileHeight,
    String tileUnit = 'ft',
    double wastagePercent = 15.0,
  }) async {
    return await ARNativeChannel.calculateTileQuantity(
      tileWidth: tileWidth,
      tileHeight: tileHeight,
      tileUnit: tileUnit,
      wastagePercent: wastagePercent,
    );
  }

  static void requestSegmentation() {}

  static void setTileDimensions(double width, double height, String unit) {}

  static Future<String?> getWallState() async {
    return await ARNativeChannel.getWallState();
  }

  static Future<void> preloadTexture(String textureUrl) async {
    await ARNativeChannel.preloadTexture(textureUrl);
  }

  static Future<void> preloadTextures(List<String> textureUrls) async {
    for (final url in textureUrls) {
      await ARNativeChannel.preloadTexture(url);
    }
  }

  static void stopCamera() {
    _controller.add(_ARUpdate(stop: true));
    ARNativeChannel.pauseSession();
  }

  @override
  State<ARCameraView> createState() => _ARCameraViewState();
}

class _ARUpdate {
  final String? stone;
  final double? opacity;
  final double? scale;
  final Offset? position;
  final double? rotation;
  final bool? showBoundary;
  final bool? stop;

  _ARUpdate({
    this.stone,
    this.opacity,
    this.scale,
    this.position,
    this.rotation,
    this.showBoundary,
    this.stop,
  });
}

class _ARCameraViewState extends State<ARCameraView>
    with WidgetsBindingObserver {
  bool _isInitialized = false;
  bool _isPermissionDenied = false;
  String? _error;
  bool _nativeARStarted = false;
  // Portrait width / height of the camera image. The view is sized to it so the whole frame shows: filling a
  // 20:9 screen cropped the 4:3 camera to its middle 60% (OnePlus dump 2026-10-27), a ~1.7x zoom that made
  // walls look much bigger and closer than they are. 3:4 until ARCore reports the real texture size.
  double _cameraAspect = 3 / 4;

  String? _displayStoneTexture;
  double _displayOpacity = 0.72;
  bool _showWallBracket = false;
  bool _is3DStudioMode = false;
  // Android ARCore availability (ARCoreManager.arAvailability); null on iOS.
  String? _arAvailability;

  StreamSubscription? _updateSubscription;
  StreamSubscription? _wallDetectedSubscription;
  StreamSubscription? _wallUpdatedSubscription;
  StreamSubscription? _wallRemovedSubscription;
  StreamSubscription? _measurementResultSubscription;
  StreamSubscription? _errorSubscription;
  StreamSubscription? _obstacleDetectedSubscription;

  List<Map<String, dynamic>> _detectedWalls = [];
  final List<Map<String, dynamic>> _detectedObstacles = [];
  String? _selectedWallId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _displayStoneTexture = widget.stoneImagePath;
    _displayOpacity = widget.opacity;

    _initializeNativeAR();
    ARCameraView.textureError.addListener(_onTextureError);
    _listenToStaticUpdates();
    _listenToNativeEvents();
  }

  @override
  void didUpdateWidget(covariant ARCameraView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stoneImagePath != widget.stoneImagePath &&
        widget.stoneImagePath != null) {
      _displayStoneTexture = widget.stoneImagePath;
      if (!_is3DStudioMode) {
        _loadAndSendTexture(widget.stoneImagePath!);
      }
      setState(() {});
    }
    if (oldWidget.opacity != widget.opacity) {
      _displayOpacity = widget.opacity;
      setState(() {});
    }
    if (oldWidget.scale != widget.scale) {
      setState(() {});
    }
  }

  Future<void> _initializeNativeAR() async {
    try {
      bool supported;
      if (defaultTargetPlatform == TargetPlatform.android) {
        var a = await ARNativeChannel.arAvailability();
        // Without Google Play Services for AR the first answer is "checking" while ARCore asks Google about the phone.
        for (var i = 0; a == 'checking' && i < 24; i++) {
          await Future.delayed(const Duration(milliseconds: 250));
          a = await ARNativeChannel.arAvailability();
        }
        _arAvailability = a;
        supported = a == 'ready';
      } else {
        supported = await ARNativeChannel.isARSupported().timeout(
          const Duration(seconds: 4),
          onTimeout: () => false,
        );
      }

      if (!supported) {
        // Simulator or non-ARKit hardware: Seamlessly activate 3D Room Studio
        if (mounted) {
          setState(() {
            _is3DStudioMode = true;
            _isInitialized = true;
          });
          widget.onError?.call();
        }
        return;
      }

      var status = await Permission.camera.request();
      if (!status.isGranted) {
        status = await Permission.camera.status;
      }

      if (!status.isGranted) {
        // Show the permission screen (retry / open Settings) instead of
        // silently dropping into the sample-photo studio.
        if (mounted) {
          setState(() {
            _isPermissionDenied = true;
            _isInitialized = true;
          });
        }
        return;
      }

      // Initialize native AR channel and room analysis
      RoomAnalysisService.instance.init();
      await ARNativeChannel.initialize();

      // Start AR session
      await ARNativeChannel.startSession();
      _nativeARStarted = true;
      ARCameraView._sentTexture = null; // a new native session has no texture yet
      _loadCameraAspect();
      // The native manager is a process singleton: drop the design left by Live AR so the ruler sees a bare wall.
      if (widget.measureOnly) await ARNativeChannel.clearTexture();
      _startIosAutoPlace();

      if (mounted) {
        setState(() => _isInitialized = true);
        widget.onReady?.call();
      }

      // Load initial texture
      if (_displayStoneTexture != null) {
        await _loadAndSendTexture(_displayStoneTexture!);
      }
    } catch (e) {
      debugPrint('[ARCameraView] native AR init failed: $e');
      if (mounted) {
        setState(() {
          _error = 'Could not start the AR camera. $e';
          _isInitialized = true;
        });
      }
    }
  }

  Future<void> _loadAndSendTexture(String assetPath) async {
    await ARCameraView._loadAndSendTexture(assetPath, _displayOpacity);
  }

  void _listenToStaticUpdates() {
    _updateSubscription = ARCameraView._controller.stream.listen((update) {
      if (!mounted) return;
      setState(() {
        if (update.stone != null) {
          _displayStoneTexture = update.stone;
          if (update.stone != null && !_is3DStudioMode) {
            _loadAndSendTexture(update.stone!);
          }
        }
        if (update.opacity != null) _displayOpacity = update.opacity!;
        if (update.showBoundary != null) {
          _showWallBracket = update.showBoundary!;
        }
        if (update.stop == true) {
          _stopNativeAR();
        }
      });
    });
  }

  void _listenToNativeEvents() {
    _wallDetectedSubscription = ARNativeChannel.onWallDetected.listen((
      wallData,
    ) {
      if (!mounted) return;
      final id = wallData['id'] as String?;
      if (id != null) {
        final wasEmpty = _detectedWalls.isEmpty;
        setState(() {
          _detectedWalls.add(wallData);
          _selectedWallId ??= id;
        });
        if (wasEmpty) HapticFeedback.mediumImpact(); // first wall lock
      }
    });

    _wallUpdatedSubscription = ARNativeChannel.onWallUpdated.listen((wallData) {
      if (!mounted) return;
      final id = wallData['id'] as String?;
      if (id != null) {
        setState(() {
          _detectedWalls = _detectedWalls
              .map((w) => w['id'] == id ? wallData : w)
              .toList();
        });
      }
    });

    _wallRemovedSubscription = ARNativeChannel.onWallRemoved.listen((wallId) {
      if (!mounted) return;
      setState(() {
        _detectedWalls.removeWhere((w) => w['id'] == wallId);
        if (_selectedWallId == wallId) {
          _selectedWallId = _detectedWalls.isNotEmpty
              ? _detectedWalls.first['id'] as String?
              : null;
        }
      });
    });

    _measurementResultSubscription = ARNativeChannel.onMeasurementResult.listen(
      (data) {
        if (!mounted) return;
        debugPrint('[ARCameraView] Measurement result: $data');
      },
    );

    _errorSubscription = ARNativeChannel.onError.listen((error) {
      if (!mounted) return;
      setState(() => _error = error);
      widget.onError?.call();
    });

    _obstacleDetectedSubscription = ARNativeChannel.onObstacleDetected.listen((
      data,
    ) {
      if (!mounted) return;
      setState(() {
        _detectedObstacles.add(data);
      });
    });
  }

  int _lastBrushMs = 0;

  void _brush(Offset point, String mode) {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastBrushMs < 30) return; // ~30 strokes a second is plenty; each one re-uploads the mask
    _lastBrushMs = now;
    ARNativeChannel.editMask(point, erase: mode == 'erase');
  }

  Timer? _iosAutoPlace;

  /// Android places the design natively (ARCoreManager.autoPlace); ARKit only places on a tap. On iOS, keep trying
  /// the screen centre until ARKit has the wall under it, so the stone appears on its own like on Android.
  void _startIosAutoPlace() {
    if (defaultTargetPlatform != TargetPlatform.iOS || widget.measureOnly) return;
    var busy = false;
    _iosAutoPlace = Timer.periodic(const Duration(milliseconds: 700), (_) async {
      final size = context.size;
      if (!mounted || busy || !_nativeARStarted || _displayStoneTexture == null || size == null) return;
      if (ARCameraView.brushMode.value != null || ARCameraView.calibrationTaps.value != null) return;
      busy = true;
      // Keeps scanning while the camera pans: each newly tracked wall under the centre gets the stone too
      // (native skips walls that already have it), so a corner fills in without tapping.
      final res = await ARNativeChannel.placeWallAtScreenPoint(Offset(size.width / 2, size.height * 0.45), auto: true);
      busy = false;
      if (res?['placed'] == true && mounted) HapticFeedback.lightImpact();
    });
  }

  Future<void> _placeDesignAt(Offset point) async {
    final dpr = MediaQuery.of(context).devicePixelRatio;
    final layer = context.size;
    debugPrint(
      '[ARCameraView] PLACE stage=flutter tap=(${point.dx.toStringAsFixed(1)},${point.dy.toStringAsFixed(1)}) '
      'dpr=$dpr layer=${layer?.width.toStringAsFixed(0)}x${layer?.height.toStringAsFixed(0)} '
      'expectedNativeView=${((layer?.width ?? 0) * dpr).round()}x${((layer?.height ?? 0) * dpr).round()} '
      'nativeStarted=$_nativeARStarted',
    );
    if (!_nativeARStarted) return;
    final res = await ARNativeChannel.placeWallAtScreenPoint(point);
    if (!mounted) return;
    debugPrint('[ARCameraView] PLACE stage=flutter result=$res');
    if (res != null && res['placed'] == true) {
      HapticFeedback.mediumImpact();
      if (res['surface'] == 'approximate') {
        LuxuryToast.show(
          context,
          message: 'Placed approximately. For true size, point at the floor for a moment, then tap where the wall meets the floor.',
        );
      }
      return;
    }
    HapticFeedback.selectionClick();
    final reason = res?['reason'] as String?;
    final message = switch (reason) {
      'floor_or_ceiling' => 'That looks like a floor or ceiling. Tap the wall.',
      'no_frame' || 'not_tracking' =>
        'AR is still getting its bearings. Move your phone slowly and try again.',
      'plane_HORIZONTAL_UPWARD_FACING' || 'plane_HORIZONTAL_DOWNWARD_FACING' =>
        'That is a floor or ceiling. Tap the wall.',
      _ =>
        'Point at the floor and move your phone slowly, then tap where the wall meets the floor.',
    };
    LuxuryToast.show(context, message: message);
  }

  /// The camera config is known a moment after the session starts; ask a few times.
  Future<void> _loadCameraAspect() async {
    for (var i = 0; i < 10 && mounted; i++) {
      final a = await ARNativeChannel.getCameraAspect();
      if (a != null && a > 0.3 && a < 1.5) {
        if (mounted && (a - _cameraAspect).abs() > 0.001) setState(() => _cameraAspect = a);
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
  }

  void _stopNativeAR() {
    ARNativeChannel.pauseSession();
    _nativeARStarted = false;
  }

  void _onTextureError() {
    final failed = ARCameraView.textureError.value;
    if (failed == null || !mounted) return;
    LuxuryToast.show(
      context,
      message: 'Could not load this design. Check your connection.',
      actionLabel: 'Retry',
      onAction: () => _loadAndSendTexture(failed),
      isError: true,
      duration: const Duration(seconds: 6),
    );
  }

  @override
  void dispose() {
    ARCameraView.textureError.removeListener(_onTextureError);
    _iosAutoPlace?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _updateSubscription?.cancel();
    _wallDetectedSubscription?.cancel();
    _wallUpdatedSubscription?.cancel();
    _wallRemovedSubscription?.cancel();
    _measurementResultSubscription?.cancel();
    _errorSubscription?.cancel();
    _obstacleDetectedSubscription?.cancel();

    if (_nativeARStarted) {
      ARNativeChannel.stopCamera();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) {
      if (_nativeARStarted) {
        ARNativeChannel.pauseSession();
      }
    } else if (state == AppLifecycleState.resumed) {
      if (_nativeARStarted) {
        ARNativeChannel.resumeSession();
      } else if (_is3DStudioMode && _arAvailability != 'unsupported') {
        _retryArCheck(); // back from the Play Store after installing AR support
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_isInitialized) {
      return _buildLoadingState();
    }

    if (_is3DStudioMode) return _buildNoCameraPanel(); // flag = no AR camera on this device

    if (_isPermissionDenied) return _buildPermissionDenied();
    if (_error != null) return _buildErrorState();

    // ARKit aspect-fills its view and raycasts in view points itself, so iOS gets the whole screen (the 3:4 box
    // left the bottom 40 % black on an iPhone 13 Pro). Android's wall mask maps camera pixels, hence the box there.
    if (defaultTargetPlatform == TargetPlatform.iOS) return _buildARStack();

    // Top-left anchored so screen and AR-view coordinates stay the same for every overlay; the rest stays black.
    // Below a 16:9 camera on a 20:9 phone sits the action row and nav bar; a charcoal panel with a gold hairline
    // makes that band part of the UI instead of an unexplained black gap.
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1A1A1A), Color(0xFF0D0D0D)],
        ),
      ),
      child: Align(
        alignment: Alignment.topCenter,
        child: AspectRatio(
          aspectRatio: _cameraAspect,
          child: _buildARStack(),
        ),
      ),
    );
  }

  Widget _buildARStack() {
    return Stack(
      fit: StackFit.expand,
      children: [
        // Native AR view
        ARNativeChannel.getARView(),

        // Tap a real wall to place the selected design on it right away (no waiting for plane detection)
        Positioned.fill(
          child: ValueListenableBuilder<String?>(
            valueListenable: ARCameraView.brushMode,
            builder: (context, mode, _) => mode == null
                ? GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTapUp: (d) => _placeDesignAt(d.localPosition),
                  )
                : GestureDetector(
                    // Brush mode: drag over the wall to paint the stone off (erase) or back on (restore).
                    behavior: HitTestBehavior.translucent,
                    onTapUp: (d) => _brush(d.localPosition, mode),
                    onPanStart: (d) => _brush(d.localPosition, mode),
                    onPanUpdate: (d) => _brush(d.localPosition, mode),
                  ),
          ),
        ),

        // Set true size: collect the four corners of something measured (shown as gold markers). Above the place layer, or the
        // taps re-place the design instead.
        ValueListenableBuilder<List<Offset>?>(
          valueListenable: ARCameraView.calibrationTaps,
          builder: (context, taps, _) => taps == null
              ? const SizedBox.shrink()
              : Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (d) {
                      if (taps.length >= 4) return;
                      HapticFeedback.selectionClick();
                      debugPrint('[Calibrate] tap ${taps.length + 1}/4 at ${d.localPosition} in ${context.size}');
                      ARCameraView.calibrationTaps.value = [...taps, d.localPosition];
                    },
                    child: Stack(
                      children: [
                        Positioned.fill(child: CustomPaint(painter: _CalibrationPainter(taps))),
                        // A way out of corner-tapping before the 4th tap (the design stays hidden until then).
                        Positioned(
                          right: 16,
                          top: MediaQuery.of(context).padding.top + 150,
                          child: material.TextButton.icon(
                            onPressed: () {
                              debugPrint('[Calibrate] cancelled after ${taps.length} taps');
                              ARCameraView.calibrationTaps.value = null;
                            },
                            style: material.TextButton.styleFrom(
                              backgroundColor: material.Colors.black.withValues(alpha: 0.6),
                              foregroundColor: material.Colors.white,
                              shape: const StadiumBorder(),
                            ),
                            icon: const Icon(material.Icons.close_rounded, size: 16),
                            label: const Text('Cancel'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
        // Wall boundary bracket (if showing)
        if (_showWallBracket && _selectedWallId != null) _buildWallBracket(),

        // Stone texture preview (small corner preview)
        if (_displayStoneTexture != null) _buildTexturePreview(),
      ],
    );
  }

  Widget _buildLoadingState() {
    return Container(
      color: material.Colors.black,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(color: Color(0xFFC8A53C)),
            const SizedBox(height: 16),
            Text(
              'Initializing AR...',
              style: TextStyle(
                color: material.Colors.white.withValues(alpha: 0.8),
                fontFamily: 'Inter',
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Detecting walls and surfaces...',
              style: TextStyle(
                color: material.Colors.white.withValues(alpha: 0.5),
                fontFamily: 'Inter',
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWallBracket() {
    // This is drawn by native AR - we don't need to draw it in Flutter
    return const SizedBox.shrink();
  }

  Widget _buildTexturePreview() {
    final texturePath = _displayStoneTexture;
    if (texturePath == null || texturePath.isEmpty) {
      return const SizedBox.shrink();
    }

    return Positioned(
      top: MediaQuery.of(context).padding.top + 120,
      right: 16,
      child: Container(
        width: 60,
        height: 60,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: material.Colors.white.withValues(alpha: 0.3),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: material.Colors.black.withValues(alpha: 0.3),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SmartStoneImage(imageUrl: texturePath, fit: BoxFit.cover),
        ),
      ),
    );
  }

  Widget _buildNoCameraPanel() {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Container(
        color: material.Colors.black,
        // Upper part of the screen: Live AR's shutter and design panel float over the lower half and covered
        // the end of this text when it was centred.
        child: Align(
          alignment: const Alignment(0, -0.35),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 36),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.straighten_rounded,
                  color: material.Colors.white.withValues(alpha: 0.55),
                  size: 48,
                ),
                const SizedBox(height: 16),
                Text(
                  switch (_arAvailability) {
                    'install' => 'Install AR support',
                    'unsupported' => 'This phone does not support AR',
                    'checking' || 'unknown' => 'Could not check AR support',
                    _ => widget.measureOnly
                        ? 'Measure needs an AR camera'
                        : 'Live AR needs an AR camera',
                  },
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: material.Colors.white,
                    fontFamily: 'Inter',
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  switch (_arAvailability) {
                    'install' =>
                      'Live AR uses Google Play Services for AR. Install it from the Play Store (free, one time), then come back here.',
                    'unsupported' =>
                      'Google has not certified this phone for AR, so walls cannot be scanned live. Use AI Studio to see any design on a photo of your room.',
                    'checking' || 'unknown' =>
                      'Connect to the internet and try again.',
                    _ =>
                      'This device or simulator has no AR camera, so walls cannot be scanned here. Open the app on a real iPhone or Android phone with AR support.',
                  },
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: material.Colors.white.withValues(alpha: 0.6),
                    fontFamily: 'Inter',
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
                if (_arAvailability != null && _arAvailability != 'ready' && _arAvailability != 'unsupported') ...[
                  const SizedBox(height: 22),
                  ElevatedButton(
                    onPressed: _arAvailability == 'install' ? _openArInstall : _retryArCheck,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFC8A53C),
                      foregroundColor: material.Colors.black,
                      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                    ),
                    child: Text(
                      _arAvailability == 'install' ? 'Install from Play Store' : 'Try Again',
                      style: const TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
                // No live AR on this phone: AI Studio shows the same design on a photo of the room.
                if (!widget.measureOnly && (_arAvailability == null || _arAvailability == 'unsupported')) ...[
                  const SizedBox(height: 22),
                  ElevatedButton(
                    onPressed: _openAiStudio,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFC8A53C),
                      foregroundColor: material.Colors.black,
                      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                    ),
                    child: const Text(
                      'Try it in AI Studio',
                      style: TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openAiStudio() {
    final stoneId = GoRouterState.of(context).uri.queryParameters['stoneId'];
    context.push(stoneId == null || stoneId.isEmpty
        ? '/ai-viz'
        : '/ai-viz?stoneId=${Uri.encodeQueryComponent(stoneId)}');
  }

  Future<void> _openArInstall() async {
    final market = Uri.parse('market://details?id=com.google.ar.core');
    if (!await launchUrl(market, mode: LaunchMode.externalApplication)) {
      await launchUrl(Uri.parse('https://play.google.com/store/apps/details?id=com.google.ar.core'),
          mode: LaunchMode.externalApplication);
    }
  }

  void _retryArCheck() {
    if (!mounted) return;
    setState(() {
      _is3DStudioMode = false;
      _isInitialized = false;
    });
    _initializeNativeAR();
  }

  Widget _buildPermissionDenied() {
    return Container(
      color: material.Colors.black,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.camera_alt_outlined,
              color: material.Colors.white.withValues(alpha: 0.5),
              size: 48,
            ),
            const SizedBox(height: 16),
            Text(
              'Camera access needed',
              style: TextStyle(
                color: material.Colors.white.withValues(alpha: 0.8),
                fontFamily: 'Inter',
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                _error ??
                    'Enable camera access to preview stones on your wall.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: material.Colors.white.withValues(alpha: 0.5),
                  fontFamily: 'Inter',
                  fontSize: 12,
                ),
              ),
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Retry matters: if the permission prompt was dismissed or the
                // status was read before the user answered, this recovers
                // without making them leave the screen.
                OutlinedButton(
                  onPressed: () {
                    setState(() {
                      _isPermissionDenied = false;
                      _error = null;
                    });
                    _initializeNativeAR();
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: material.Colors.white,
                    side: BorderSide(
                      color: material.Colors.white.withValues(alpha: 0.4),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                  child: const Text(
                    'Try Again',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                ElevatedButton(
                  onPressed: () => openAppSettings(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFC8A53C),
                    foregroundColor: material.Colors.black,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                  child: const Text(
                    'Open Settings',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState() {
    return Container(
      color: material.Colors.black,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.error_outline,
                color: material.Colors.red.withValues(alpha: 0.8),
                size: 48,
              ),
              const SizedBox(height: 16),
              Text(
                _error ?? 'Unknown error',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: material.Colors.white.withValues(alpha: 0.8),
                  fontFamily: 'Inter',
                  fontSize: 14,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ElevatedButton.icon(
                    onPressed: () {
                      setState(() {
                        _error = null;
                        _isPermissionDenied = false;
                        _isInitialized = false;
                      });
                      _initializeNativeAR();
                    },
                    icon: const Icon(Icons.refresh, size: 16),
                    label: const Text(
                      'Retry',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFC8A53C),
                      foregroundColor: material.Colors.black,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Gold markers (and the outline through them) for the four calibration corners.
class _CalibrationPainter extends CustomPainter {
  _CalibrationPainter(this.taps);
  final List<Offset> taps;

  @override
  void paint(Canvas canvas, Size size) {
    const gold = Color(0xFFD4AF37);
    final line = Paint()..color = gold..strokeWidth = 2.5;
    for (var i = 1; i < taps.length; i++) {
      canvas.drawLine(taps[i - 1], taps[i], line);
    }
    if (taps.length == 4) canvas.drawLine(taps[3], taps[0], line);
    for (final p in taps) {
      canvas.drawCircle(p, 11, Paint()..color = const Color(0x73000000));
      canvas.drawCircle(p, 7, Paint()..color = gold);
    }
  }

  @override
  bool shouldRepaint(_CalibrationPainter old) => old.taps != taps;
}
