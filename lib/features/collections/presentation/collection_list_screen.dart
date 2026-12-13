import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grazia_stones/shared/widgets/floating_glass_cart_bar.dart';
import 'package:go_router/go_router.dart';
import 'package:grazia_stones/core/widgets/animated_widgets.dart';
import 'package:grazia_stones/shared/theme/colors.dart';
import 'package:grazia_stones/shared/theme/theme_provider.dart';
import 'package:grazia_stones/core/di.dart';
import 'package:grazia_stones/core/models/collection.dart';
import 'package:grazia_stones/shared/widgets/smart_stone_image.dart';
import 'package:grazia_stones/shared/widgets/loading_skeleton.dart';

/// Fetch collections from repository (Supabase with robust fallback to authentic PDF catalogue dataset)
final collectionsProvider = FutureProvider.autoDispose<List<Collection>>((ref) async {
  final repo = ref.watch(stoneRepositoryProvider);
  return repo.getCollections();
});

class CollectionListScreen extends ConsumerStatefulWidget {
  const CollectionListScreen({super.key});

  @override
  ConsumerState<CollectionListScreen> createState() => _CollectionListScreenState();
}

class _CollectionListScreenState extends ConsumerState<CollectionListScreen> {
  /// Open boxes, outermost first. Empty = the top-level collections page.
  List<CatalogueNode> _path = const [];
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  final ScrollController _scrollController = ScrollController();

  final List<String> _categories = ['All', ...CatalogueGroups.all];
  late final Map<String, GlobalKey> _chipKeys = {for (final c in _categories) c: GlobalKey()};

  /// The chip matching the open box ('All' at the top level, null inside a PDF book).
  String? get _selectedChip {
    if (_path.isEmpty) return 'All';
    final n = _path.last;
    return _path.length == 1 && n.children.isEmpty && n.groups.length == 1 && n.title == CatalogueGroups.boxTitle(n.groups.first)
        ? n.groups.first
        : null;
  }

  /// Select a chip: 'All' or one legacy group.
  void _select(String cat) => _go(cat == 'All' ? const [] : [CatalogueNode.forGroup(cat)]);

  /// Open a box one level deeper; back returns to its parent.
  void _open(CatalogueNode node) => _go([..._path, node]);

  void _back() => _go(_path.sublist(0, _path.length - 1));

  /// Show [path], keep the selected chip on screen and go back to the top.
  void _go(List<CatalogueNode> path) {
    setState(() => _path = path);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chip = _chipKeys[_selectedChip]?.currentContext;
      if (chip != null) Scrollable.ensureVisible(chip, alignment: 0.5, duration: const Duration(milliseconds: 250));
      if (_scrollController.hasClients) {
        _scrollController.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = ref.watch(themePaletteProvider);
    final collectionsAsync = ref.watch(collectionsProvider);
    final listed = collectionsAsync.valueOrNull?.where((c) => c.isListed).toList();
    final inGroup = _path.isNotEmpty;
    // Inside a box count only its series (it said '37 Collections & Series' on every level).
    final listedCount = listed == null ? null : (inGroup ? _path.last.members(listed).length : listed.length);

    // Inside a box back goes up one level (series -> its book -> collections), not out of the tab.
    return PopScope(
      canPop: !inGroup,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && inGroup) _back();
      },
      child: Scaffold(
      backgroundColor: palette.background,
      body: CustomScrollView(
        controller: _scrollController,
        physics: const BouncingScrollPhysics(),
        slivers: [
          // App Bar with prominent expanded header and pinned compact title on scroll
          SliverAppBar(
            backgroundColor: palette.background,
            surfaceTintColor: Colors.transparent,
            expandedHeight: 165,
            pinned: true,
            elevation: 0,
            scrolledUnderElevation: 2,
            shadowColor: Colors.black.withValues(alpha: 0.08),
            automaticallyImplyLeading: false,
            leading: inGroup
                ? IconButton(
                    tooltip: 'Back',
                    onPressed: _back,
                    icon: Icon(Icons.arrow_back_ios_new_rounded, color: palette.textPrimary, size: 18),
                  )
                : null,
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Center(
                  child: IconButton(
                    onPressed: () => context.push('/catalogue'),
                    tooltip: 'Full Catalogue',
                    icon: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: palette.surface,
                        shape: BoxShape.circle,
                        border: Border.all(color: palette.border),
                      ),
                      child: Icon(Icons.menu_book_rounded, color: palette.primary, size: 20),
                    ),
                  ),
                ),
              ),
            ],
            flexibleSpace: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final top = constraints.biggest.height;
                final statusBar = MediaQuery.of(context).padding.top;
                final collapsedHeight = kToolbarHeight + statusBar;
                const expandedHeight = 165.0;
                final t = ((top - collapsedHeight) / (expandedHeight - collapsedHeight)).clamp(0.0, 1.0);

                return Container(
                  color: palette.background,
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Stack(
                        children: [
                          // Expanded large header with title + subtitle
                          Positioned(
                            left: 0,
                            bottom: 14,
                            child: Opacity(
                              opacity: t,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    inGroup ? _path.last.title : 'Collections',
                                    style: GoogleFonts.playfairDisplay(
                                      fontSize: inGroup ? 24 : 30,
                                      fontWeight: FontWeight.w700,
                                      color: palette.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    listedCount == null ? 'Loading...' : inGroup ? '$listedCount Series' : '$listedCount Collections & Series',
                                    style: GoogleFonts.inter(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: palette.primary,
                                      letterSpacing: 1.0,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          // Collapsed compact title (visible in app bar when scrolled)
                          Positioned(
                            left: 0,
                            top: 0,
                            bottom: 0,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Opacity(
                                opacity: (1.0 - t * 2.0).clamp(0.0, 1.0),
                                child: Text(
                                  'Collections',
                                  style: GoogleFonts.playfairDisplay(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w700,
                                    color: palette.textPrimary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          // Search Field
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Container(
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: palette.border),
                ),
                child: TextField(
                  controller: _searchController,
                  onChanged: (val) => setState(() => _searchQuery = val.trim().toLowerCase()),
                  style: GoogleFonts.inter(fontSize: 14, color: palette.textPrimary),
                  decoration: InputDecoration(
                    hintText: 'Search ${listedCount ?? ''} collections (e.g. Mountain, Rustic, Hexa)...',
                    hintStyle: GoogleFonts.inter(fontSize: 13, color: palette.textTertiary),
                    prefixIcon: Icon(Icons.search_rounded, color: palette.primary, size: 20),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: Icon(Icons.clear_rounded, color: palette.textTertiary, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  ),
                ),
              ),
            ),
          ),

          // Category Chips
          SliverToBoxAdapter(
            child: Container(
              height: 40,
              margin: const EdgeInsets.only(bottom: 12),
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: _categories.length,
                itemBuilder: (context, i) {
                  final cat = _categories[i];
                  final isSelected = _selectedChip == cat;
                  return Padding(
                    key: _chipKeys[cat],
                    padding: const EdgeInsets.only(right: 8),
                    child: GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        _select(cat);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                          color: isSelected ? palette.primary : palette.surface,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: isSelected ? palette.primary : palette.border,
                            width: 1,
                          ),
                        ),
                        child: Center(
                          child: Text(
                            cat,
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                              color: isSelected ? Colors.black : palette.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),

          // Collections Content
          collectionsAsync.when(
            loading: () => const SliverPadding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 100),
              sliver: SliverToBoxAdapter(
                child: CollectionListSkeleton(),
              ),
            ),
            error: (e, _) => SliverFillRemaining(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.cloud_off_rounded, size: 48, color: palette.textTertiary),
                      const SizedBox(height: 16),
                      Text(
                        'Unable to Load Collections',
                        style: GoogleFonts.playfairDisplay(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Please check your connection and try again.',
                        style: GoogleFonts.inter(fontSize: 13, color: palette.textSecondary),
                      ),
                      const SizedBox(height: 20),
                      ElevatedButton.icon(
                        onPressed: () => ref.invalidate(collectionsProvider),
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('Retry'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: palette.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            data: (collections) {
              final nonTest = collections.where((c) => c.isListed).toList();

              final baseList = nonTest.isEmpty ? collections : nonTest;

              // Filter by the open box
              final categoryFiltered = _path.isEmpty
                  ? (baseList.toList()..sort((a, b) => a.catalogueRank.compareTo(b.catalogueRank)))
                  : _path.last.members(baseList);

              // Filter by search query
              final displayList = categoryFiltered.where((c) {
                if (_searchQuery.isEmpty) return true;
                return c.displayName.toLowerCase().contains(_searchQuery) ||
                       c.name.toLowerCase().contains(_searchQuery) ||
                       c.description.toLowerCase().contains(_searchQuery) ||
                       c.dimensionSpec.toLowerCase().contains(_searchQuery);
              }).toList();

              // Top level: the client's PDF collections, then the older series boxes (kept, nothing removed).
              // Inside a PDF book with sections (Cultured Volume Series): its section boxes.
              final List<CatalogueNode>? boxes = _searchQuery.isNotEmpty || nonTest.isEmpty
                  ? null
                  : _path.isEmpty
                      ? [
                          ...catalogueBooks,
                          for (final g in CatalogueGroups.all) CatalogueNode.forGroup(g),
                          const CatalogueNode(CatalogueGroups.more, groups: [CatalogueGroups.more]),
                        ]
                      : _path.last.children.isNotEmpty
                          ? _path.last.children
                          : null;
              if (boxes != null) {
                return SliverPadding(
                  padding: EdgeInsets.fromLTRB(16, 4, 16, shellScrollBottomInset(context, ref)),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final node = boxes[index];
                        final members = node.members(nonTest);
                        if (members.isEmpty) return const SizedBox.shrink();
                        return FadeInStagger(
                          index: index,
                          delay: const Duration(milliseconds: 70),
                          child: _GroupBox(
                            node: node,
                            members: members,
                            palette: palette,
                            onOpenGroup: () => _open(node),
                          ),
                        );
                      },
                      childCount: boxes.length,
                    ),
                  ),
                );
              }

              if (displayList.isEmpty) {
                return SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.search_off_rounded, size: 48, color: palette.textTertiary),
                          const SizedBox(height: 16),
                          Text(
                            'No Collections Found',
                            style: GoogleFonts.playfairDisplay(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: palette.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Try changing your search term or category filter.',
                            style: GoogleFonts.inter(fontSize: 13, color: palette.textSecondary),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }

              return SliverPadding(
                padding: EdgeInsets.fromLTRB(16, 4, 16, shellScrollBottomInset(context, ref)),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final collection = displayList[index];
                      return _CollectionCard(collection: collection, palette: palette);
                    },
                    childCount: displayList.length,
                  ),
                ),
              );
            },
          ),
        ],
      ),
      ),
    );
  }
}

/// One box on the collections page. A box holding a single collection
/// (Exclusive Patina, Premium 3D Surface) opens that collection directly; the
/// others open their series list.
class _GroupBox extends StatelessWidget {
  final CatalogueNode node;
  final List<Collection> members;
  final LuxuryPalette palette;
  final VoidCallback onOpenGroup;

  const _GroupBox({
    required this.node,
    required this.members,
    required this.palette,
    required this.onOpenGroup,
  });

  @override
  Widget build(BuildContext context) {
    final single = node.children.isEmpty && members.length == 1;
    final image = members.first.cardImage;
    final designs = members.fold<int>(0, (sum, c) => sum + c.stoneCount);
    final subtitle = single
        ? '$designs authentic designs'
        : node.children.isNotEmpty
            ? '${node.children.length} sections • ${node.children.map((c) => c.title).join(', ')}'
            : '${members.length} series • ${members.map((c) => c.displayName.replaceAll(RegExp(r' (Ledge )?Series$'), '')).take(3).join(', ')}';

    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Asian Paints Style Architectural Arched Frame ──
          ApplePressable(
            pressedScale: 0.975,
            onTap: () {
              if (single) {
                context.push('/collections/${members.first.id}');
              } else {
                onOpenGroup();
              }
            },
            child: Container(
              height: 200,
              width: double.infinity,
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(56),
                  bottom: Radius.circular(20),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.10),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(56),
                      bottom: Radius.circular(20),
                    ),
                    child: SmartStoneImage(
                      imageUrl: image.startsWith('http') ? image : null,
                      localAsset: !image.startsWith('http') ? image : null,
                      fit: BoxFit.cover,
                      alignment: Alignment.center,
                      fallbackColor: palette.surfaceDark,
                    ),
                  ),
                  // Subtle ambient scrim
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(56),
                        bottom: Radius.circular(20),
                      ),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.25),
                          Colors.black.withValues(alpha: 0.60),
                        ],
                      ),
                    ),
                  ),
                  // Floating Gold Circular Action Button (↗) matching Asian Paints benchmark
                  Positioned(
                    right: 14,
                    bottom: 14,
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFFE5C158), Color(0xFFC59B27)],
                        ),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFD4AF37).withValues(alpha: 0.45),
                            blurRadius: 12,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.arrow_outward_rounded,
                          color: Colors.black,
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          // ── Clean Editorial Title & Subtitle Below the Arch ──
          GestureDetector(
            onTap: () {
              if (single) {
                context.push('/collections/${members.first.id}');
              } else {
                onOpenGroup();
              }
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    node.title,
                    style: GoogleFonts.playfairDisplay(
                      color: palette.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.2,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: GoogleFonts.inter(
                      color: palette.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                      height: 1.25,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CollectionCard extends StatelessWidget {
  final Collection collection;
  final LuxuryPalette palette;

  const _CollectionCard({required this.collection, required this.palette});

  @override
  Widget build(BuildContext context) {
    final image = collection.cardImage;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      height: 184,
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: palette.border, width: 0.8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(19),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              HapticFeedback.lightImpact();
              context.push('/collections/${collection.id}');
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Background material texture directly from extracted PDF catalogue banners
                SmartStoneImage(
                  imageUrl: image.startsWith('http') ? image : null,
                  localAsset: !image.startsWith('http') ? image : null,
                  fit: BoxFit.cover,
                  alignment: Alignment.center,
                  fallbackColor: palette.surfaceDark,
                ),

                // Luxury dark gradient overlay
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.20),
                        Colors.black.withValues(alpha: 0.60),
                        Colors.black.withValues(alpha: 0.94),
                      ],
                      stops: const [0.0, 0.40, 1.0],
                    ),
                  ),
                ),

                // Content
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Specs badges row from authentic PDF data
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(alpha: 0.65),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: palette.primary.withValues(alpha: 0.8),
                                          width: 0.8,
                                        ),
                                      ),
                                      child: Text(
                                        '${collection.stoneCount} ${collection.stoneCount == 1 ? 'SURFACE' : 'SURFACES'}',
                                        style: GoogleFonts.inter(
                                          color: palette.primary,
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 1.0,
                                        ),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(alpha: 0.55),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: Colors.white.withValues(alpha: 0.3),
                                          width: 0.8,
                                        ),
                                      ),
                                      child: Text(
                                        collection.thicknessSpec,
                                        style: GoogleFonts.inter(
                                          color: Colors.white,
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    if (collection.coverageSpec.isNotEmpty)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(alpha: 0.55),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: Colors.white.withValues(alpha: 0.3),
                                          width: 0.8,
                                        ),
                                      ),
                                      child: Text(
                                        collection.coverageSpec,
                                        style: GoogleFonts.inter(
                                          color: Colors.white.withValues(alpha: 0.9),
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  collection.displayName,
                                  style: GoogleFonts.playfairDisplay(
                                    color: Colors.white,
                                    fontSize: 21,
                                    fontWeight: FontWeight.w800,
                                    height: 1.15,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  'Size: ${collection.dimensionSpec}',
                                  style: GoogleFonts.inter(
                                    color: Colors.white.withValues(alpha: 0.85),
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: palette.primary,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: palette.primary.withValues(alpha: 0.4),
                                  blurRadius: 10,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.arrow_forward_rounded,
                              color: Colors.black,
                              size: 18,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
