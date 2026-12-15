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
  /// Titles of the open boxes, outermost first (`/collections/box?p=..&p=..`). Empty = top level.
  final List<String> path;
  const CollectionListScreen({super.key, this.path = const []});

  @override
  ConsumerState<CollectionListScreen> createState() => _CollectionListScreenState();
}

/// The top-level boxes: the client's PDF collections, then the older series boxes (kept, nothing removed).
final List<CatalogueNode> _rootBoxes = [
  ...catalogueBooks,
  for (final g in CatalogueGroups.all) CatalogueNode.forGroup(g),
  const CatalogueNode(CatalogueGroups.more, groups: [CatalogueGroups.more]),
];

/// Resolve [titles] to nodes; stops at the first unknown title.
List<CatalogueNode> _resolve(List<String> titles) {
  final out = <CatalogueNode>[];
  var level = _rootBoxes;
  for (final t in titles) {
    final n = level.where((n) => n.title == t).firstOrNull;
    if (n == null) break;
    out.add(n);
    level = n.children;
  }
  return out;
}

class _CollectionListScreenState extends ConsumerState<CollectionListScreen> {
  late final List<CatalogueNode> _path = _resolve(widget.path);
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  /// Each box is its own page, so system back / swipe returns to the parent
  /// at the same scroll position (the old in-page state jumped to the top).
  void _open(CatalogueNode node) => context.push(Uri(
        path: '/collections/box',
        queryParameters: {'p': [for (final n in _path) n.title, node.title]},
      ).toString());

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = ref.watch(themePaletteProvider);
    final collectionsAsync = ref.watch(collectionsProvider);
    final listed = collectionsAsync.valueOrNull?.where((c) => c.isListed).toList();
    final inGroup = _path.isNotEmpty;
    final title = inGroup ? _path.last.title : 'Collections';
    // Where am I: "Collections › Cultured Volume Series" above the title.
    final trail = ['Collections', for (final n in _path.take(_path.length - 1)) n.title].join('  ›  ');
    // Inside a box count only its series.
    final listedCount = listed == null ? null : (inGroup ? _path.last.members(listed).length : listed.length);

    return Scaffold(
      backgroundColor: palette.background,
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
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
                    onPressed: () => context.pop(),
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
                      padding: EdgeInsets.only(left: inGroup ? 56 : 20, right: 20),
                      child: Stack(
                        children: [
                          Positioned(
                            left: inGroup ? -36 : 0,
                            right: 0,
                            bottom: 14,
                            child: Opacity(
                              opacity: t,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (inGroup) ...[
                                    Text(
                                      trail.toUpperCase(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.inter(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                        color: palette.textTertiary,
                                        letterSpacing: 1.2,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                  ],
                                  Text(
                                    title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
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
                          // Compact title when scrolled: the open box, not always "Collections".
                          Positioned(
                            left: 0,
                            right: 48,
                            top: 0,
                            bottom: 0,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Opacity(
                                opacity: (1.0 - t * 2.0).clamp(0.0, 1.0),
                                child: Text(
                                  title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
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

          // Search Field (the All / Grazia / Exclusive... chip strip was removed on the client's request)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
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
                      ? _rootBoxes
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
                            'Try a different search term.',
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
                      return _SeriesBox(collection: collection, palette: palette);
                    },
                    childCount: displayList.length,
                  ),
                ),
              );
            },
          ),
        ],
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
    final designs = members.fold<int>(0, (sum, c) => sum + c.stoneCount);
    return _ArchBox(
      title: node.title,
      subtitle: single
          ? '$designs authentic designs'
          : node.children.isNotEmpty
              ? '${node.children.length} sections • ${node.children.map((c) => c.title).join(', ')}'
              : '${members.length} series • ${members.map((c) => c.displayName.replaceAll(RegExp(r' (Ledge )?Series$'), '')).take(3).join(', ')}',
      image: members.first.cardImage,
      palette: palette,
      onTap: single ? () => context.push('/collections/${members.first.id}') : onOpenGroup,
    );
  }
}

/// A series inside a box: same arch box as the levels above, so every
/// collection looks the same all the way down.
class _SeriesBox extends StatelessWidget {
  final Collection collection;
  final LuxuryPalette palette;
  const _SeriesBox({required this.collection, required this.palette});

  @override
  Widget build(BuildContext context) {
    final c = collection;
    final size = c.dimensionSpec;
    return _ArchBox(
      title: c.displayName,
      subtitle: [
        '${c.stoneCount} ${c.stoneCount == 1 ? 'design' : 'designs'}',
        if (size.isNotEmpty) size,
      ].join(' • '),
      image: c.cardImage,
      palette: palette,
      onTap: () {
        HapticFeedback.lightImpact();
        context.push('/collections/${c.id}');
      },
    );
  }
}

class _ArchBox extends StatelessWidget {
  final String title;
  final String subtitle;
  final String image;
  final LuxuryPalette palette;
  final VoidCallback onTap;

  const _ArchBox({
    required this.title,
    required this.subtitle,
    required this.image,
    required this.palette,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Asian Paints Style Architectural Arched Frame ──
          ApplePressable(
            pressedScale: 0.975,
            onTap: onTap,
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
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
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
