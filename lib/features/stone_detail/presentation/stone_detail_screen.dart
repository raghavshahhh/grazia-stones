import 'package:grazia_stones/core/utils/formatters.dart';
import 'dart:async';
import 'dart:ui' as ui;
import 'package:grazia_stones/features/wishlist/wishlist_feedback.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grazia_stones/core/models/stone.dart';
import 'package:grazia_stones/core/providers/stone_providers.dart';
import 'package:grazia_stones/shared/theme/colors.dart';
import 'package:grazia_stones/shared/theme/theme_provider.dart';
import 'package:grazia_stones/shared/widgets/smart_stone_image.dart';
import 'package:grazia_stones/features/cart/presentation/cart_screen.dart';
import 'package:grazia_stones/features/wishlist/providers/wishlist_provider.dart';
import 'package:grazia_stones/shared/widgets/luxury_toast.dart';
import 'package:grazia_stones/features/stone_detail/presentation/stone_fullscreen_viewer.dart';

class StoneDetailScreen extends ConsumerStatefulWidget {
  final String stoneId;

  const StoneDetailScreen({super.key, required this.stoneId});

  @override
  ConsumerState<StoneDetailScreen> createState() => _StoneDetailScreenState();
}

class _StoneDetailScreenState extends ConsumerState<StoneDetailScreen>
    with SingleTickerProviderStateMixin {
  int _currentImageIndex = 0;
  final PageController _pageCtrl = PageController();

  // Area Estimator State
  double _areaSqFt = 150.0;
  double _wastagePercent = 0.15; // 15% standard recommended

  bool _justAdded = false;
  Timer? _justAddedTimer;
  late AnimationController _cartBtnAnimController;
  late Animation<double> _cartBtnScaleAnim;

  @override
  void initState() {
    super.initState();
    _cartBtnAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
    _cartBtnScaleAnim = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(
          begin: 1.0,
          end: 0.92,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 35,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: 0.92,
          end: 1.06,
        ).chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 45,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: 1.06,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 20,
      ),
    ]).animate(_cartBtnAnimController);
  }

  @override
  void dispose() {
    _justAddedTimer?.cancel();
    _cartBtnAnimController.dispose();
    _pageCtrl.dispose();
    super.dispose();
  }

  void _openViewer(
    Stone stone,
    List<String> images,
    int index, {
    bool start3D = false,
  }) {
    final thickness = stone.thicknessMm ?? 0;
    Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => StoneFullscreenViewer(
          title: stone.name,
          images: images,
          labels: stone.colourLabels(images.length),
          initialIndex: index,
          thicknessMm: thickness > 0 ? thickness : 20,
          start3D: start3D,
        ),
      ),
    );
  }

  void _handleAddToCart(Stone stone, LuxuryPalette palette) {
    HapticFeedback.heavyImpact();
    _cartBtnAnimController.forward(from: 0.0);
    ref.read(cartProvider.notifier).addItem(stone);

    _justAddedTimer?.cancel();
    setState(() => _justAdded = true);
    _justAddedTimer = Timer(const Duration(milliseconds: 2600), () {
      if (mounted) setState(() => _justAdded = false);
    });

    LuxuryToast.show(
      context,
      message: '${stone.name} added to Cart',
      icon: Icons.check_circle_rounded,
      iconColor: const Color(0xFF10B981),
      actionLabel: 'View Cart',
      onAction: () => context.push('/cart'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = ref.watch(themePaletteProvider);
    final stoneAsync = ref.watch(stoneByIdProvider(widget.stoneId));

    return stoneAsync.when(
      loading: () => Scaffold(
        backgroundColor: palette.background,
        appBar: AppBar(
          backgroundColor: palette.background,
          elevation: 0,
          leading: IconButton(
            onPressed: () => context.pop(),
            icon: Icon(
              Icons.arrow_back_ios_new_rounded,
              color: palette.textPrimary,
              size: 18,
            ),
          ),
        ),
        body: Center(child: CircularProgressIndicator(color: palette.primary)),
      ),
      error: (e, _) => _buildNotFound(palette),
      data: (stone) {
        if (stone == null) {
          return _buildNotFound(palette);
        }
        return _buildStoneDetail(palette, stone);
      },
    );
  }

  Widget _buildNotFound(LuxuryPalette palette) {
    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        elevation: 0,
        leading: IconButton(
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/collections');
            }
          },
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: palette.textPrimary,
            size: 18,
          ),
        ),
        title: Text(
          'Stone Details',
          style: GoogleFonts.playfairDisplay(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: palette.textPrimary,
          ),
        ),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: palette.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: palette.border),
                  ),
                  child: Icon(
                    Icons.search_off_rounded,
                    color: palette.textTertiary,
                    size: 32,
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Stone Not Found',
                  style: GoogleFonts.playfairDisplay(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'The specific stone surface requested is unavailable or has been re-indexed in our active quarry catalogue.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    color: palette.textSecondary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 28),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => context.go('/collections'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: palette.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                    child: Text(
                      'Browse Collection',
                      style: GoogleFonts.inter(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () => context.go('/home'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: palette.textPrimary,
                      side: BorderSide(color: palette.border),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      'Back to Home',
                      style: GoogleFonts.inter(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The stone and the shade on screen, so AR and AI Studio open the exact design being looked at.
  String _designQuery(Stone stone) =>
      '?stoneId=${Uri.encodeQueryComponent(stone.id)}${_currentImageIndex > 0 ? '&colour=$_currentImageIndex' : ''}';

  Widget _buildStoneDetail(LuxuryPalette palette, Stone stone) {
    final images = stone.images.isNotEmpty
        ? stone.images
        : [stone.imageUrl ?? ''];

    // Calculation values
    final totalAreaWithWastage = _areaSqFt * (1 + _wastagePercent);
    final int? boxesNeeded = stone.sqftPerBox > 0
        ? (totalAreaWithWastage / stone.sqftPerBox).ceil()
        : null;
    final totalEstimatedCost = totalAreaWithWastage * stone.pricePerSqFt;

    return Scaffold(
      backgroundColor: palette.background,
      body: Stack(
        children: [
          CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              // 1. Top Image Viewer
              SliverAppBar(
                expandedHeight: 410,
                pinned: true,
                backgroundColor: palette.background,
                elevation: 0,
                leading: IconButton(
                  onPressed: () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      final col = stone.collection.isNotEmpty
                          ? stone.collection
                          : 'Exclusive Collection';
                      context.go('/collections/$col');
                    }
                  },
                  icon: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: palette.surface.withValues(alpha: 0.90),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: palette.border.withValues(alpha: 0.6),
                        width: 0.8,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.12),
                          blurRadius: 10,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 16,
                      color: palette.textPrimary,
                    ),
                  ),
                ),
                actions: [
                  IconButton(
                    onPressed: () => toggleWishlistWithFeedback(
                      context,
                      ref,
                      stone.id,
                      stoneName: stone.name,
                    ),
                    icon: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: palette.surface.withValues(alpha: 0.90),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: palette.border.withValues(alpha: 0.6),
                          width: 0.8,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.12),
                            blurRadius: 10,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Icon(
                        ref.watch(
                              wishlistProvider.select(
                                (w) => w.contains(stone.id),
                              ),
                            )
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        size: 18,
                        color:
                            ref.watch(
                              wishlistProvider.select(
                                (w) => w.contains(stone.id),
                              ),
                            )
                            ? const Color(0xFFE53935)
                            : palette.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                flexibleSpace: FlexibleSpaceBar(
                  // Light status-bar icons over the photo (top scrim below keeps them readable on pale stones);
                  // gone once the bar collapses onto the page colour.
                  background: AnnotatedRegion<SystemUiOverlayStyle>(
                    value: SystemUiOverlayStyle.light,
                    child: Stack(
                    fit: StackFit.expand,
                    children: [
                      PageView.builder(
                        controller: _pageCtrl,
                        itemCount: images.length,
                        onPageChanged: (i) =>
                            setState(() => _currentImageIndex = i),
                        itemBuilder: (context, i) {
                          return GestureDetector(
                            onTap: () => _openViewer(stone, images, i),
                            child: i == 0
                                ? SmartStoneImage(
                                    imageUrl: images[i],
                                    fit: BoxFit.cover,
                                    palette: palette,
                                  )
                                : Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      ImageFiltered(
                                        imageFilter: ui.ImageFilter.blur(
                                          sigmaX: 24,
                                          sigmaY: 24,
                                        ),
                                        child: SmartStoneImage(
                                          imageUrl: images[i],
                                          fit: BoxFit.cover,
                                          palette: palette,
                                        ),
                                      ),
                                      ColoredBox(
                                        color: Colors.black.withValues(
                                          alpha: 0.28,
                                        ),
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 56,
                                        ),
                                        child: SmartStoneImage(
                                          imageUrl: images[i],
                                          fit: BoxFit.contain,
                                          palette: palette,
                                        ),
                                      ),
                                    ],
                                  ),
                          );
                        },
                      ),
                      // Top scrim behind the status bar so the light icons read on pale stone photos
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: 110,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.black.withValues(alpha: 0.35),
                                  Colors.transparent,
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      // Subtle dark vignette gradient scrim so white tags pop clearly
                      Positioned(
                        bottom: 0,
                        left: 0,
                        right: 0,
                        height: 120,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.transparent,
                                  Colors.black.withValues(alpha: 0.65),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (stone.lengthCm != null &&
                          stone.widthCm != null &&
                          stone.lengthCm! > 0 &&
                          stone.widthCm! > 0)
                        Positioned(
                          left: 16,
                          bottom: 42,
                          child: IgnorePointer(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6.5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.55),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.20),
                                  width: 0.8,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.straighten_rounded,
                                    color: Color(0xFFF3E5AB),
                                    size: 14,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Each piece: ${(stone.lengthCm! * 10).round()} × ${(stone.widthCm! * 10).round()} mm',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 0.2,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      Positioned(
                        right: 16,
                        bottom: 42,
                        child: GestureDetector(
                          onTap: () => _openViewer(
                            stone,
                            images,
                            _currentImageIndex,
                            start3D: true,
                          ),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6.5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.20),
                                width: 0.8,
                              ),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.threed_rotation_rounded,
                                  color: Color(0xFFF3E5AB),
                                  size: 15,
                                ),
                                SizedBox(width: 6),
                                Text(
                                  '360° 3D',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      // Asian Paints Signature Active Gold Carousel Indicator
                      if (images.length > 1)
                        Positioned(
                          bottom: 20,
                          left: 0,
                          right: 0,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: List.generate(
                              images.length,
                              (i) => AnimatedContainer(
                                duration: const Duration(milliseconds: 250),
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 3,
                                ),
                                width: i == _currentImageIndex ? 22 : 6,
                                height: 4,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(3),
                                  color: i == _currentImageIndex
                                      ? const Color(0xFFD4AF37)
                                      : Colors.white.withValues(alpha: 0.40),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  )),
                ),
              ),

              // 2. Main Content Sheet (Overlapping Curved Architectural Card)
              SliverToBoxAdapter(
                child: Transform.translate(
                  offset: const Offset(0, -16),
                  child: Container(
                    decoration: BoxDecoration(
                      color: palette.background,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(26),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.08),
                          blurRadius: 16,
                          offset: const Offset(0, -4),
                        ),
                      ],
                    ),
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Subtle drag handle pill
                        Center(
                          child: Container(
                            width: 36,
                            height: 4,
                            decoration: BoxDecoration(
                              color: palette.border.withValues(alpha: 0.8),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),

                        // Collection Badge & In Stock
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4.5,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFC5A059).withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: const Color(0xFFD4AF37).withValues(alpha: 0.35),
                                  width: 0.8,
                                ),
                              ),
                              child: Text(
                                stone.collection.toUpperCase(),
                                style: GoogleFonts.inter(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.2,
                                  color: const Color(0xFFC5A059),
                                ),
                              ),
                            ),
                            const Spacer(),
                            if (stone.inStock)
                              Row(
                                children: [
                                  Container(
                                    width: 7,
                                    height: 7,
                                    decoration: const BoxDecoration(
                                      color: Color(0xFF2E7D32),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'In Stock (Certified Quarry)',
                                    style: GoogleFonts.inter(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: const Color(0xFF2E7D32),
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),

                        const SizedBox(height: 12),

                        // Stone Name
                        Text(
                          stone.name,
                          style: GoogleFonts.playfairDisplay(
                            fontSize: 27,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                            color: palette.textPrimary,
                          ),
                        ),

                        const SizedBox(height: 6),

                        // Price
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              Formatters.priceTag(stone.pricePerSqFt),
                              style: GoogleFonts.inter(
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.4,
                                color: palette.textPrimary,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              Formatters.unitSuffix(stone.pricePerSqFt, '/ sq ft'),
                              style: GoogleFonts.inter(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                                color: palette.textSecondary,
                              ),
                            ),
                            const Spacer(),
                            if (stone.rating > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFF9E6),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: const Color(0xFFFFD54F), width: 0.6),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.star_rounded,
                                      color: Color(0xFFFFA000),
                                      size: 16,
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      stone.rating.toStringAsFixed(1),
                                      style: GoogleFonts.inter(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: const Color(0xFF5D4037),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),

                        // Colour Swatches
                        if (images.length > 1) ...[
                          const SizedBox(height: 20),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'COLOURS & FINISHES  •  ${images.length}',
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.6,
                                  color: palette.textTertiary,
                                ),
                              ),
                              Text(
                                stone.colourLabels(images.length)[_currentImageIndex],
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: palette.primary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            height: 76,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: images.length,
                              separatorBuilder: (_, _) => const SizedBox(width: 12),
                              itemBuilder: (_, i) {
                                final on = i == _currentImageIndex;
                                return GestureDetector(
                                  onTap: () {
                                    setState(() => _currentImageIndex = i);
                                    _pageCtrl.animateToPage(
                                      i,
                                      duration: const Duration(milliseconds: 260),
                                      curve: Curves.easeOut,
                                    );
                                  },
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    width: 76,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(15),
                                      border: Border.all(
                                        color: on ? const Color(0xFFD4AF37) : palette.border,
                                        width: on ? 2.5 : 1,
                                      ),
                                      boxShadow: on
                                          ? [
                                              BoxShadow(
                                                color: const Color(0xFFD4AF37).withValues(alpha: 0.28),
                                                blurRadius: 8,
                                                offset: const Offset(0, 2),
                                              ),
                                            ]
                                          : null,
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(12.5),
                                      child: SmartStoneImage(
                                        imageUrl: images[i],
                                        fit: BoxFit.cover,
                                        palette: palette,
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],

                        const SizedBox(height: 22),

                        // 3. Asian Paints Style 3-Column Luxury Visualizer Dock
                        Row(
                          children: [
                            _buildVisualizerCard(
                              context: context,
                              palette: palette,
                              icon: Icons.view_in_ar_rounded,
                              title: 'Live AR',
                              subtitle: 'Wall View',
                              isPrimary: true,
                              onTap: () => context.push('/ar-view${_designQuery(stone)}'),
                            ),
                            const SizedBox(width: 10),
                            _buildVisualizerCard(
                              context: context,
                              palette: palette,
                              icon: Icons.auto_awesome_rounded,
                              title: 'AI Studio',
                              subtitle: 'Room Render',
                              isPrimary: false,
                              onTap: () => context.push('/ai-viz${_designQuery(stone)}'),
                            ),
                            const SizedBox(width: 10),
                            _buildVisualizerCard(
                              context: context,
                              palette: palette,
                              icon: Icons.threed_rotation_rounded,
                              title: '3D Wall',
                              subtitle: 'Pattern Grid',
                              isPrimary: false,
                              onTap: () => context.push(
                                '/measure/tile-visualizer?stoneId=${stone.id}',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        // Free swatch of this design; more designs can be added on the sample page.
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () => context.push('/sample-order?stoneId=${Uri.encodeComponent(stone.id)}'),
                            icon: Icon(Icons.inventory_2_outlined, size: 16, color: palette.primary),
                            label: Text(
                              'Order a free sample',
                              style: GoogleFonts.inter(fontWeight: FontWeight.w700, color: palette.primary),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(color: palette.primary.withValues(alpha: 0.6)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                          ),
                        ),

                        const SizedBox(height: 24),

                      // 4. Architectural Specifications Grid
                      Text(
                        'ARCHITECTURAL SPECIFICATIONS',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.8,
                          color: palette.textTertiary,
                        ),
                      ),
                      const SizedBox(height: 14),
                      GridView.count(
                        padding: EdgeInsets.zero,
                        crossAxisCount: 2,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                        childAspectRatio: 2.2,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        // Real catalogue values only. Missing fields used to show invented specs
                        // (GR-STONE, 20 mm, '< 0.15% absorption' on every product); now the tile is hidden.
                        children: [
                          for (final (label, value) in [
                            ('Product Code', stone.productCode),
                            ('Finish', stone.finish),
                            ('Thickness', stone.thickness),
                            ('Size / Types', stone.size),
                            ('Sqft / Box', stone.sqftPerBox > 0 ? '${stone.sqftPerBox.toStringAsFixed(2)} Sqft' : ''),
                            ('Texture', stone.texture),
                            ('Series', stone.collection),
                          ])
                            if (value.isNotEmpty) _buildSpecTile(palette, label, value),
                        ],
                      ),

                      const SizedBox(height: 28),

                      // 5. Area & Cost Estimator Card
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: palette.surface,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: palette.border),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.02),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.calculate_outlined,
                                  color: palette.primary,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Area & Material Estimator',
                                  style: GoogleFonts.inter(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: palette.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Surface Area Required (sq ft)',
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                color: palette.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                activeTrackColor: palette.primary,
                                inactiveTrackColor: palette.border,
                                thumbColor: palette.primary,
                                overlayColor: palette.primary.withValues(
                                  alpha: 0.1,
                                ),
                              ),
                              child: Slider(
                                value: _areaSqFt,
                                min: 20,
                                max: 1000,
                                divisions: 98,
                                label: '${_areaSqFt.toInt()} sq ft',
                                onChanged: (v) => setState(() => _areaSqFt = v),
                              ),
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '${_areaSqFt.toInt()} sq ft',
                                  style: GoogleFonts.inter(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: palette.textPrimary,
                                  ),
                                ),
                                Text(
                                  'Wastage buffer:',
                                  style: GoogleFonts.inter(
                                    fontSize: 12,
                                    color: palette.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [5, 10, 15, 20].map((percent) {
                                final isSelected =
                                    (_wastagePercent * 100).toInt() == percent;
                                return ChoiceChip(
                                  label: Text(
                                    '$percent% ${percent == 15 ? '(Rec.)' : ''}',
                                  ),
                                  selected: isSelected,
                                  onSelected: (_) => setState(
                                    () => _wastagePercent = percent / 100.0,
                                  ),
                                  selectedColor: palette.primary.withValues(
                                    alpha: 0.15,
                                  ),
                                  labelStyle: GoogleFonts.inter(
                                    fontSize: 11,
                                    fontWeight: isSelected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: isSelected
                                        ? palette.primary
                                        : palette.textSecondary,
                                  ),
                                );
                              }).toList(),
                            ),
                            const Divider(height: 28),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Total Area (incl. buffer):',
                                  style: GoogleFonts.inter(
                                    fontSize: 13,
                                    color: palette.textSecondary,
                                  ),
                                ),
                                Text(
                                  '${totalAreaWithWastage.toInt()} sq ft',
                                  style: GoogleFonts.inter(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: palette.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  stone.sqftPerBox > 0
                                      ? 'Estimated Boxes (${stone.sqftPerBox.toStringAsFixed(1)} sq.ft/box):'
                                      : 'Coverage / Packaging:',
                                  style: GoogleFonts.inter(
                                    fontSize: 13,
                                    color: palette.textSecondary,
                                  ),
                                ),
                                Text(
                                  boxesNeeded != null
                                      ? '$boxesNeeded boxes'
                                      : 'Coverage unavailable',
                                  style: GoogleFonts.inter(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: palette.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Est. Material Cost:',
                                  style: GoogleFonts.inter(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: palette.textPrimary,
                                  ),
                                ),
                                Text(
                                  stone.hasPrice ? '₹${totalEstimatedCost.toInt()}' : 'On request',
                                  style: GoogleFonts.inter(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: palette.primary,
                                  ),
                                ),
                              ],
                            ),
                            // This stone on a wall at its true piece size, with the piece count.
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton.icon(
                                onPressed: () => context.push('/measure/tile-visualizer?stoneId=${Uri.encodeQueryComponent(stone.id)}'),
                                icon: Icon(Icons.auto_awesome_rounded, size: 16, color: palette.primary),
                                label: Text(
                                  'See it on my wall',
                                  style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700, color: palette.primary),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 28),

                      // Description
                      Text(
                        'ABOUT THIS SURFACE',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.8,
                          color: palette.textTertiary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        stone.description.isEmpty
                            ? 'A masterclass in natural stone aesthetics. Sourced from premier quarries with bookmatched slab availability for dramatic architectural statements.'
                            : stone.description,
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          color: palette.textSecondary,
                          height: 1.5,
                        ),
                      ),

                      const SizedBox(height: 140),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),

          // 6. Sticky Bottom Action Bar (Luxury Asian Paints Split Floating Dock)
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 14,
                bottom: MediaQuery.of(context).padding.bottom > 0
                    ? MediaQuery.of(context).padding.bottom + 8
                    : 16,
              ),
              decoration: BoxDecoration(
                color: palette.surface.withValues(alpha: 0.98),
                border: Border(
                  top: BorderSide(color: palette.border, width: 0.9),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 20,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: Builder(
                builder: (context) {
                  final cartItems = ref.watch(cartProvider);
                  final inCartItem = cartItems
                      .where((i) => i.stone.id == stone.id)
                      .firstOrNull;
                  final isInCart = inCartItem != null;
                  final inCartQty = inCartItem?.quantity ?? 0;
                  final isGreen = _justAdded || isInCart;

                  return Row(
                    children: [
                      // Left: Price & certification summary
                      Expanded(
                        flex: 4,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              Formatters.priceTag(stone.pricePerSqFt),
                              style: GoogleFonts.inter(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                color: palette.textPrimary,
                                letterSpacing: -0.3,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFF10B981),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    'Quarry Direct • GST Incl.',
                                    style: GoogleFonts.inter(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w500,
                                      color: palette.textTertiary,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),

                      // Right: Gold Pill Action Button
                      Expanded(
                        flex: 6,
                        child: ScaleTransition(
                          scale: _cartBtnScaleAnim,
                          child: SizedBox(
                            height: 48,
                            child: ElevatedButton(
                              onPressed: () => _handleAddToCart(stone, palette),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: isGreen
                                    ? const Color(0xFF10B981)
                                    : palette.primary,
                                foregroundColor: Colors.white,
                                elevation: 2,
                                shadowColor: (isGreen
                                        ? const Color(0xFF10B981)
                                        : palette.primary)
                                    .withValues(alpha: 0.35),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(24),
                                ),
                                padding: const EdgeInsets.symmetric(horizontal: 16),
                              ),
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 250),
                                transitionBuilder: (child, anim) => FadeTransition(
                                  opacity: anim,
                                  child: ScaleTransition(scale: anim, child: child),
                                ),
                                child: Row(
                                  key: ValueKey<String>(
                                    'btn_${_justAdded}_${isInCart}_$inCartQty',
                                  ),
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      isGreen
                                          ? Icons.check_circle_rounded
                                          : Icons.shopping_bag_outlined,
                                      size: 18,
                                      color: Colors.white,
                                    ),
                                    const SizedBox(width: 7),
                                    Text(
                                      _justAdded
                                          ? 'Added ✓'
                                          : isInCart
                                              ? 'In Cart ($inCartQty)'
                                              : 'Add to Cart',
                                      style: GoogleFonts.inter(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.2,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVisualizerCard({
    required BuildContext context,
    required LuxuryPalette palette,
    required IconData icon,
    required String title,
    required String subtitle,
    required bool isPrimary,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
          decoration: BoxDecoration(
            color: isPrimary
                ? palette.primary.withValues(alpha: 0.08)
                : palette.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isPrimary
                  ? palette.primary.withValues(alpha: 0.5)
                  : palette.border,
              width: isPrimary ? 1.2 : 0.9,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: isPrimary
                      ? palette.primary
                      : const Color(0xFFFBF7EE),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  color: isPrimary ? Colors.white : const Color(0xFFC5A059),
                  size: 19,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                title,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: palette.textPrimary,
                ),
                maxLines: 1,
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: GoogleFonts.inter(
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                  color: palette.textTertiary,
                ),
                maxLines: 1,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSpecTile(LuxuryPalette palette, String label, String value) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 10,
              fontWeight: FontWeight.w500,
              color: palette.textTertiary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: GoogleFonts.inter(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: palette.textPrimary,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
