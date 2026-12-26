import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MiAnimeApp());
}

const Color kBgColor = Color(0xFF0F111A);
const Color kSurfaceColor = Color(0xFF1A1D2B);
const Color kAccentColor = Color(0xFFFF4D6D);

class MiAnimeApp extends StatelessWidget {
  const MiAnimeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mi Anime',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        useMaterial3: true,
        scaffoldBackgroundColor: kBgColor,
        colorScheme: ColorScheme.fromSeed(
          seedColor: kAccentColor,
          brightness: Brightness.dark,
          surface: kSurfaceColor,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: kBgColor,
          elevation: 0,
        ),
      ),
      home: const MainShell(),
    );
  }
}

class AnimeItem {
  final int id;
  final String title;
  final String imageUrl;
  final String bannerUrl;
  final double score;
  final String synopsis;
  final String status;
  final int? episodes;
  final List<String> genres;
  final String? trailerUrl;

  AnimeItem({
    required this.id,
    required this.title,
    required this.imageUrl,
    required this.bannerUrl,
    required this.score,
    required this.synopsis,
    required this.status,
    required this.episodes,
    required this.genres,
    required this.trailerUrl,
  });

  static const Map<String, String> _genreTranslations = {
    'Action': 'Acción',
    'Adventure': 'Aventura',
    'Comedy': 'Comedia',
    'Drama': 'Drama',
    'Ecchi': 'Ecchi',
    'Fantasy': 'Fantasía',
    'Horror': 'Terror',
    'Mahou Shoujo': 'Chicas mágicas',
    'Mecha': 'Mecha',
    'Music': 'Música',
    'Mystery': 'Misterio',
    'Psychological': 'Psicológico',
    'Romance': 'Romance',
    'Sci-Fi': 'Sci-Fi',
    'Slice of Life': 'Recuentos de la vida',
    'Sports': 'Deportes',
    'Supernatural': 'Sobrenatural',
    'Thriller': 'Suspenso',
  };

  static String translateGenre(String raw) => _genreTranslations[raw] ?? raw;

  static String _translateStatus(String? raw) {
    switch (raw) {
      case 'RELEASING':
        return 'En emisión';
      case 'FINISHED':
        return 'Finalizado';
      case 'NOT_YET_RELEASED':
        return 'Próximamente';
      case 'CANCELLED':
        return 'Cancelado';
      case 'HIATUS':
        return 'En pausa';
      default:
        return 'Desconocido';
    }
  }

  static String _cleanHtml(String? text) {
    if (text == null || text.trim().isEmpty) {
      return 'Sin sinopsis disponible.';
    }
    return text
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('&quot;', '"')
        .replaceAll('&amp;', '&')
        .replaceAll('&#039;', "'")
        .trim();
  }

  factory AnimeItem.fromAniList(Map<String, dynamic> json) {
    final titleMap = json['title'] as Map<String, dynamic>?;
    final english = titleMap?['english'] as String?;
    final romaji = titleMap?['romaji'] as String?;
    final title = (english != null && english.trim().isNotEmpty)
        ? english
        : (romaji ?? 'Sin título');

    final cover = json['coverImage'] as Map<String, dynamic>?;
    final img = (cover?['extraLarge'] as String?) ??
        (cover?['large'] as String?) ??
        '';
    final banner = (json['bannerImage'] as String?) ?? '';

    final avgScore = (json['averageScore'] as num?)?.toDouble() ?? 0.0;
    final rawGenres = (json['genres'] as List<dynamic>?) ?? [];
    final genreNames = rawGenres.map((g) => g.toString()).toList();

    final trailer = json['trailer'] as Map<String, dynamic>?;
    String? trailerUrl;
    if (trailer != null &&
        trailer['site'] == 'youtube' &&
        trailer['id'] != null) {
      trailerUrl = 'https://www.youtube.com/watch?v=${trailer['id']}';
    }

    return AnimeItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      title: title,
      imageUrl: img,
      bannerUrl: banner,
      score: avgScore / 10.0,
      synopsis: _cleanHtml(json['description'] as String?),
      status: _translateStatus(json['status'] as String?),
      episodes: (json['episodes'] as num?)?.toInt(),
      genres: genreNames,
      trailerUrl: trailerUrl,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'image_url': imageUrl,
        'banner_url': bannerUrl,
        'score': score,
        'synopsis': synopsis,
        'status': status,
        'episodes': episodes,
        'genres': genres,
        'trailer_url': trailerUrl,
      };

  factory AnimeItem.fromMap(Map<String, dynamic> map) => AnimeItem(
        id: (map['id'] as num?)?.toInt() ?? 0,
        title: (map['title'] as String?) ?? 'Sin título',
        imageUrl: (map['image_url'] as String?) ?? '',
        bannerUrl: (map['banner_url'] as String?) ?? '',
        score: (map['score'] as num?)?.toDouble() ?? 0.0,
        synopsis: (map['synopsis'] as String?) ?? 'Sin sinopsis disponible.',
        status: (map['status'] as String?) ?? 'Desconocido',
        episodes: (map['episodes'] as num?)?.toInt(),
        genres: ((map['genres'] as List<dynamic>?) ?? [])
            .map((e) => e.toString())
            .toList(),
        trailerUrl: map['trailer_url'] as String?,
      );
}

class SavedAnimeEntry {
  final AnimeItem item;
  final String listStatus; // 'watching', 'plan', 'completed'
  final int watchedEpisodes;

  SavedAnimeEntry({
    required this.item,
    required this.listStatus,
    required this.watchedEpisodes,
  });

  SavedAnimeEntry copyWith({
    String? listStatus,
    int? watchedEpisodes,
  }) {
    return SavedAnimeEntry(
      item: item,
      listStatus: listStatus ?? this.listStatus,
      watchedEpisodes: watchedEpisodes ?? this.watchedEpisodes,
    );
  }

  Map<String, dynamic> toMap() => {
        'item': item.toMap(),
        'list_status': listStatus,
        'watched_episodes': watchedEpisodes,
      };

  factory SavedAnimeEntry.fromMap(Map<String, dynamic> map) {
    return SavedAnimeEntry(
      item: AnimeItem.fromMap(map['item'] as Map<String, dynamic>),
      listStatus: (map['list_status'] as String?) ?? 'plan',
      watchedEpisodes: (map['watched_episodes'] as num?)?.toInt() ?? 0,
    );
  }
}

class AniListService {
  static const String _endpoint = 'https://graphql.anilist.co';
  static const String _query = '''
    query (\$page: Int, \$perPage: Int, \$search: String, \$genre: String, \$status: MediaStatus, \$sort: [MediaSort]) {
      Page(page: \$page, perPage: \$perPage) {
        pageInfo {
          hasNextPage
        }
        media(type: ANIME, isAdult: false, search: \$search, genre: \$genre, status: \$status, sort: \$sort) {
          id
          title { romaji english }
          coverImage { large extraLarge }
          bannerImage
          averageScore
          description(asHtml: false)
          status
          episodes
          genres
          trailer { id site }
        }
      }
    }
  ''';

  static Future<AniListPageResult> fetchAnime({
    required int page,
    int perPage = 24,
    String? search,
    String? genre,
    String? status,
    List<String> sort = const ['TRENDING_DESC'],
  }) async {
    final variables = <String, dynamic>{
      'page': page,
      'perPage': perPage,
      'sort': sort,
    };
    if (search != null && search.trim().isNotEmpty) {
      variables['search'] = search.trim();
    }
    if (genre != null && genre.isNotEmpty) {
      variables['genre'] = genre;
    }
    if (status != null && status.isNotEmpty) {
      variables['status'] = status;
    }

    final response = await http
        .post(
          Uri.parse(_endpoint),
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          body: jsonEncode({
            'query': _query,
            'variables': variables,
          }),
        )
        .timeout(const Duration(seconds: 15));

    if (response.statusCode != 200) {
      throw Exception('HTTP ${response.statusCode}');
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final pageJson = decoded['data']?['Page'] as Map<String, dynamic>?;
    final hasNextPage =
        (pageJson?['pageInfo']?['hasNextPage'] as bool?) ?? false;
    final mediaList = (pageJson?['media'] as List<dynamic>?) ?? [];
    final items = mediaList
        .map((e) => AnimeItem.fromAniList(e as Map<String, dynamic>))
        .where((a) => a.id != 0)
        .toList();

    return AniListPageResult(items: items, hasNextPage: hasNextPage);
  }
}

class AniListPageResult {
  final List<AnimeItem> items;
  final bool hasNextPage;
  AniListPageResult({required this.items, required this.hasNextPage});
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  static const _libraryKey = 'library_v2';
  static const _oldFavKey = 'favorites_v2';
  static const _gridColsKey = 'grid_cols_v2';

  int _selectedIndex = 0; // 0: Inicio, 1: Explorar, 2: Mi Lista, 3: Ajustes
  int _gridColumns = 2;
  List<SavedAnimeEntry> _library = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final prefs = await SharedPreferences.getInstance();
    final cols = prefs.getInt(_gridColsKey);
    if (cols == 2 || cols == 3) {
      _gridColumns = cols!;
    }

    final rawLib = prefs.getString(_libraryKey);
    if (rawLib != null && rawLib.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawLib) as List<dynamic>;
        _library = decoded
            .map((e) => SavedAnimeEntry.fromMap(e as Map<String, dynamic>))
            .toList();
      } catch (_) {}
    } else {
      // Migrar favoritos de la versión anterior si existen
      final oldRaw = prefs.getString(_oldFavKey);
      if (oldRaw != null && oldRaw.isNotEmpty) {
        try {
          final decoded = jsonDecode(oldRaw) as List<dynamic>;
          _library = decoded
              .map(
                (e) => SavedAnimeEntry(
                  item: AnimeItem.fromMap(e as Map<String, dynamic>),
                  listStatus: 'plan',
                  watchedEpisodes: 0,
                ),
              )
              .toList();
          await _saveLibrary();
        } catch (_) {}
      }
    }

    if (mounted) setState(() {});
  }

  Future<void> _saveLibrary() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _libraryKey,
      jsonEncode(_library.map((e) => e.toMap()).toList()),
    );
  }

  Future<void> _setGridColumns(int cols) async {
    setState(() => _gridColumns = cols);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_gridColsKey, cols);
  }

  SavedAnimeEntry? _getEntry(int id) {
    for (final entry in _library) {
      if (entry.item.id == id) return entry;
    }
    return null;
  }

  Future<void> _upsertEntry(SavedAnimeEntry entry) async {
    setState(() {
      final idx = _library.indexWhere((e) => e.item.id == entry.item.id);
      if (idx >= 0) {
        _library[idx] = entry;
      } else {
        _library.insert(0, entry);
      }
    });
    await _saveLibrary();
  }

  Future<void> _removeEntry(int id) async {
    setState(() => _library.removeWhere((e) => e.item.id == id));
    await _saveLibrary();
  }

  Future<void> _clearLibrary() async {
    setState(() => _library.clear());
    await _saveLibrary();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          IndexedStack(
            index: _selectedIndex,
            children: [
              HomePage(
                gridColumns: _gridColumns,
                getEntry: _getEntry,
                onUpsertEntry: _upsertEntry,
                onRemoveEntry: _removeEntry,
              ),
              ExplorePage(
                gridColumns: _gridColumns,
                getEntry: _getEntry,
                onUpsertEntry: _upsertEntry,
                onRemoveEntry: _removeEntry,
              ),
              MyListPage(
                library: _library,
                gridColumns: _gridColumns,
                getEntry: _getEntry,
                onUpsertEntry: _upsertEntry,
                onRemoveEntry: _removeEntry,
              ),
              SettingsPage(
                library: _library,
                gridColumns: _gridColumns,
                onGridColumnsChanged: _setGridColumns,
                onClearLibrary: _clearLibrary,
              ),
            ],
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: MediaQuery.of(context).padding.bottom + 14,
            child: Center(
              child: ExpandingPillDock(
                selectedIndex: _selectedIndex,
                onSelect: (index) {
                  setState(() => _selectedIndex = index);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ExpandingPillDock extends StatefulWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  const ExpandingPillDock({
    super.key,
    required this.selectedIndex,
    required this.onSelect,
  });

  @override
  State<ExpandingPillDock> createState() => _ExpandingPillDockState();
}

class _ExpandingPillDockState extends State<ExpandingPillDock> {
  bool _expanded = false;
  Timer? _autoHideTimer;

  @override
  void dispose() {
    _autoHideTimer?.cancel();
    super.dispose();
  }

  void _restartTimer() {
    _autoHideTimer?.cancel();
    _autoHideTimer = Timer(const Duration(seconds: 5), () {
      if (mounted && _expanded) {
        setState(() => _expanded = false);
      }
    });
  }

  void _toggle() {
    setState(() => _expanded = !_expanded);
    if (_expanded) {
      _restartTimer();
    } else {
      _autoHideTimer?.cancel();
    }
  }

  void _handleSelect(int index) {
    widget.onSelect(index);
    _autoHideTimer?.cancel();
    setState(() => _expanded = false);
  }

  Widget _dockItem({
    required IconData icon,
    required IconData activeIcon,
    required String label,
    required int index,
  }) {
    final selected = widget.selectedIndex == index;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => _handleSelect(index),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                selected ? activeIcon : icon,
                size: 20,
                color: selected ? kAccentColor : Colors.white70,
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected ? kAccentColor : Colors.white70,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final maxWidth = (MediaQuery.of(context).size.width - 28).clamp(280.0, 360.0);

    return ClipRRect(
      borderRadius: BorderRadius.circular(32),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          width: _expanded ? maxWidth : 54,
          height: 58,
          padding: EdgeInsets.symmetric(horizontal: _expanded ? 8 : 3),
          decoration: BoxDecoration(
            color: Color.fromARGB(_expanded ? 205 : 175, 22, 25, 38),
            borderRadius: BorderRadius.circular(32),
            border: Border.all(
              color: const Color.fromARGB(65, 255, 255, 255),
              width: 1,
            ),
            boxShadow: const [
              BoxShadow(
                color: Color.fromARGB(120, 0, 0, 0),
                blurRadius: 18,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (_expanded) ...[
                _dockItem(
                  icon: Icons.home_outlined,
                  activeIcon: Icons.home_rounded,
                  label: 'Inicio',
                  index: 0,
                ),
                _dockItem(
                  icon: Icons.explore_outlined,
                  activeIcon: Icons.explore,
                  label: 'Explorar',
                  index: 1,
                ),
              ],
              GestureDetector(
                onTap: _toggle,
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: kAccentColor,
                    boxShadow: [
                      BoxShadow(
                        color: Color.fromARGB(110, 255, 77, 109),
                        blurRadius: 14,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                  child: AnimatedRotation(
                    turns: _expanded ? 0.125 : 0.0,
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOutCubic,
                    child: const Icon(
                      Icons.grid_view_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                ),
              ),
              if (_expanded) ...[
                _dockItem(
                  icon: Icons.bookmark_outline,
                  activeIcon: Icons.bookmark,
                  label: 'Mi Lista',
                  index: 2,
                ),
                _dockItem(
                  icon: Icons.settings_outlined,
                  activeIcon: Icons.settings,
                  label: 'Ajustes',
                  index: 3,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class HomePage extends StatefulWidget {
  final int gridColumns;
  final SavedAnimeEntry? Function(int id) getEntry;
  final Future<void> Function(SavedAnimeEntry entry) onUpsertEntry;
  final Future<void> Function(int id) onRemoveEntry;

  const HomePage({
    super.key,
    required this.gridColumns,
    required this.getEntry,
    required this.onUpsertEntry,
    required this.onRemoveEntry,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final ScrollController _scrollController = ScrollController();
  final PageController _bannerController = PageController(viewportFraction: 0.9);

  List<AnimeItem> _featured = [];
  List<AnimeItem> _airing = [];
  int _page = 1;
  bool _hasNextPage = true;
  bool _isLoading = true;
  bool _isLoadingMore = false;
  int _bannerIndex = 0;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadInitial();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _bannerController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 300 &&
        !_isLoadingMore &&
        !_isLoading &&
        _hasNextPage) {
      _loadMore();
    }
  }

  Future<void> _loadInitial() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _page = 1;
    });

    try {
      final result = await AniListService.fetchAnime(
        page: 1,
        perPage: 20,
        status: 'RELEASING',
        sort: const ['TRENDING_DESC'],
      );
      if (mounted) {
        setState(() {
          _featured = result.items.take(6).toList();
          _airing = result.items;
          _hasNextPage = result.hasNextPage;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'No se pudo cargar Inicio.\nDetalle: $e';
        });
      }
    }
  }

  Future<void> _loadMore() async {
    setState(() => _isLoadingMore = true);
    final nextPage = _page + 1;
    try {
      final result = await AniListService.fetchAnime(
        page: nextPage,
        perPage: 20,
        status: 'RELEASING',
        sort: const ['TRENDING_DESC'],
      );
      if (mounted) {
        setState(() {
          _page = nextPage;
          _airing.addAll(result.items);
          _hasNextPage = result.hasNextPage;
          _isLoadingMore = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  void _openDetail(AnimeItem item) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AnimeDetailPage(
          item: item,
          getEntry: widget.getEntry,
          onUpsertEntry: widget.onUpsertEntry,
          onRemoveEntry: widget.onRemoveEntry,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Text(
              'MI',
              style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1),
            ),
            Text(
              'ANIME',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                letterSpacing: 1,
                color: kAccentColor,
              ),
            ),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_errorMessage!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: _loadInitial,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Reintentar'),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadInitial,
                  child: CustomScrollView(
                    controller: _scrollController,
                    slivers: [
                      if (_featured.isNotEmpty)
                        SliverToBoxAdapter(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(
                                padding: EdgeInsets.fromLTRB(16, 4, 16, 10),
                                child: Text(
                                  'Tendencias',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              SizedBox(
                                height: 195,
                                child: PageView.builder(
                                  controller: _bannerController,
                                  itemCount: _featured.length,
                                  onPageChanged: (i) =>
                                      setState(() => _bannerIndex = i),
                                  itemBuilder: (context, index) {
                                    final item = _featured[index];
                                    final img = item.bannerUrl.isNotEmpty
                                        ? item.bannerUrl
                                        : item.imageUrl;
                                    return Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6),
                                      child: GestureDetector(
                                        onTap: () => _openDetail(item),
                                        child: ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(18),
                                          child: Stack(
                                            fit: StackFit.expand,
                                            children: [
                                              if (img.isNotEmpty)
                                                Image.network(
                                                  img,
                                                  fit: BoxFit.cover,
                                                  errorBuilder: (_, __, ___) =>
                                                      Container(
                                                          color: kSurfaceColor),
                                                )
                                              else
                                                Container(color: kSurfaceColor),
                                              const DecoratedBox(
                                                decoration: BoxDecoration(
                                                  gradient: LinearGradient(
                                                    begin: Alignment.topCenter,
                                                    end: Alignment.bottomCenter,
                                                    stops: [0.3, 1.0],
                                                    colors: [
                                                      Colors.transparent,
                                                      Color.fromARGB(
                                                          235, 10, 12, 18),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                              Positioned(
                                                left: 14,
                                                right: 14,
                                                bottom: 14,
                                                child: Row(
                                                  children: [
                                                    Expanded(
                                                      child: Text(
                                                        item.title,
                                                        maxLines: 2,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: const TextStyle(
                                                          fontSize: 16,
                                                          fontWeight:
                                                              FontWeight.bold,
                                                        ),
                                                      ),
                                                    ),
                                                    const SizedBox(width: 8),
                                                    Container(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                        horizontal: 8,
                                                        vertical: 4,
                                                      ),
                                                      decoration: BoxDecoration(
                                                        color: kAccentColor,
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(10),
                                                      ),
                                                      child: Text(
                                                        item.score > 0
                                                            ? '★ ${item.score.toStringAsFixed(1)}'
                                                            : 'Nuevo',
                                                        style: const TextStyle(
                                                          fontSize: 11,
                                                          fontWeight:
                                                              FontWeight.bold,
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
                                    );
                                  },
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: List.generate(
                                  _featured.length,
                                  (i) => AnimatedContainer(
                                    duration: const Duration(milliseconds: 220),
                                    margin: const EdgeInsets.symmetric(
                                        horizontal: 3),
                                    width: i == _bannerIndex ? 18 : 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      color: i == _bannerIndex
                                          ? kAccentColor
                                          : Colors.white24,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      const SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(16, 20, 16, 10),
                          child: Text(
                            'En emisión ahora',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        sliver: SliverGrid(
                          delegate: SliverChildBuilderDelegate(
                            (context, index) {
                              final item = _airing[index];
                              return _AnimeCard(
                                item: item,
                                entry: widget.getEntry(item.id),
                                onTap: () => _openDetail(item),
                              );
                            },
                            childCount: _airing.length,
                          ),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: widget.gridColumns,
                            childAspectRatio: 0.66,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 10,
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 18, bottom: 100),
                          child: _isLoadingMore
                              ? const Center(child: CircularProgressIndicator())
                              : const SizedBox.shrink(),
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }
}

class _GenreOption {
  final String label;
  final String? value;
  const _GenreOption(this.label, this.value);
}

class _SortOption {
  final String label;
  final String value;
  const _SortOption(this.label, this.value);
}

class ExplorePage extends StatefulWidget {
  final int gridColumns;
  final SavedAnimeEntry? Function(int id) getEntry;
  final Future<void> Function(SavedAnimeEntry entry) onUpsertEntry;
  final Future<void> Function(int id) onRemoveEntry;

  const ExplorePage({
    super.key,
    required this.gridColumns,
    required this.getEntry,
    required this.onUpsertEntry,
    required this.onRemoveEntry,
  });

  @override
  State<ExplorePage> createState() => _ExplorePageState();
}

class _ExplorePageState extends State<ExplorePage> {
  static const List<_GenreOption> _genres = [
    _GenreOption('Todos', null),
    _GenreOption('Acción', 'Action'),
    _GenreOption('Aventura', 'Adventure'),
    _GenreOption('Fantasía', 'Fantasy'),
    _GenreOption('Comedia', 'Comedy'),
    _GenreOption('Romance', 'Romance'),
    _GenreOption('Misterio', 'Mystery'),
    _GenreOption('Sci-Fi', 'Sci-Fi'),
    _GenreOption('Drama', 'Drama'),
    _GenreOption('Sobrenatural', 'Supernatural'),
    _GenreOption('Deportes', 'Sports'),
    _GenreOption('Terror', 'Horror'),
    _GenreOption('Recuentos', 'Slice of Life'),
    _GenreOption('Psicológico', 'Psychological'),
    _GenreOption('Mecha', 'Mecha'),
  ];

  static const List<_SortOption> _sorts = [
    _SortOption('Tendencia', 'TRENDING_DESC'),
    _SortOption('Mejor puntuación', 'SCORE_DESC'),
    _SortOption('Más populares', 'POPULARITY_DESC'),
    _SortOption('Más recientes', 'START_DATE_DESC'),
  ];

  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  List<AnimeItem> _items = [];
  int _genreIndex = 0;
  int _sortIndex = 1;
  int _page = 1;
  bool _hasNextPage = true;
  bool _isLoading = true;
  bool _isLoadingMore = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _fetchFirstPage();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 300 &&
        !_isLoadingMore &&
        !_isLoading &&
        _hasNextPage) {
      _fetchMore();
    }
  }

  Future<void> _fetchFirstPage() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _page = 1;
    });

    try {
      final query = _searchController.text.trim();
      final result = await AniListService.fetchAnime(
        page: 1,
        perPage: 24,
        search: query.isNotEmpty ? query : null,
        genre: _genres[_genreIndex].value,
        sort: [_sorts[_sortIndex].value],
      );
      if (mounted) {
        setState(() {
          _items = result.items;
          _hasNextPage = result.hasNextPage;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'No se pudo cargar el catálogo.\nDetalle: $e';
        });
      }
    }
  }

  Future<void> _fetchMore() async {
    setState(() => _isLoadingMore = true);
    final nextPage = _page + 1;
    try {
      final query = _searchController.text.trim();
      final result = await AniListService.fetchAnime(
        page: nextPage,
        perPage: 24,
        search: query.isNotEmpty ? query : null,
        genre: _genres[_genreIndex].value,
        sort: [_sorts[_sortIndex].value],
      );
      if (mounted) {
        setState(() {
          _page = nextPage;
          _items.addAll(result.items);
          _hasNextPage = result.hasNextPage;
          _isLoadingMore = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  void _openDetail(AnimeItem item) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AnimeDetailPage(
          item: item,
          getEntry: widget.getEntry,
          onUpsertEntry: widget.onUpsertEntry,
          onRemoveEntry: widget.onRemoveEntry,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Explorar',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          PopupMenuButton<int>(
            icon: const Icon(Icons.sort_rounded),
            tooltip: 'Ordenar por',
            onSelected: (index) {
              setState(() => _sortIndex = index);
              _fetchFirstPage();
            },
            itemBuilder: (context) => List.generate(
              _sorts.length,
              (i) => PopupMenuItem(
                value: i,
                child: Row(
                  children: [
                    Icon(
                      i == _sortIndex
                          ? Icons.radio_button_checked
                          : Icons.radio_button_off,
                      size: 18,
                      color: i == _sortIndex ? kAccentColor : Colors.white54,
                    ),
                    const SizedBox(width: 8),
                    Text(_sorts[i].label),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
            child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _fetchFirstPage(),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Buscar anime...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _searchController.clear();
                          setState(() {});
                          _fetchFirstPage();
                        },
                      )
                    : null,
                filled: true,
                fillColor: kSurfaceColor,
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          SizedBox(
            height: 42,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              scrollDirection: Axis.horizontal,
              itemCount: _genres.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final g = _genres[index];
                return ChoiceChip(
                  label: Text(g.label),
                  selected: index == _genreIndex,
                  onSelected: (_) {
                    setState(() => _genreIndex = index);
                    _fetchFirstPage();
                  },
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _errorMessage != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(_errorMessage!, textAlign: TextAlign.center),
                              const SizedBox(height: 12),
                              FilledButton.icon(
                                onPressed: _fetchFirstPage,
                                icon: const Icon(Icons.refresh),
                                label: const Text('Reintentar'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : _items.isEmpty
                        ? const Center(
                            child: Text('No se encontraron resultados.'),
                          )
                        : RefreshIndicator(
                            onRefresh: _fetchFirstPage,
                            child: GridView.builder(
                              controller: _scrollController,
                              padding:
                                  const EdgeInsets.fromLTRB(14, 4, 14, 100),
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: widget.gridColumns,
                                childAspectRatio: 0.66,
                                crossAxisSpacing: 10,
                                mainAxisSpacing: 10,
                              ),
                              itemCount:
                                  _items.length + (_isLoadingMore ? 1 : 0),
                              itemBuilder: (context, index) {
                                if (index >= _items.length) {
                                  return const Center(
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2),
                                  );
                                }
                                final item = _items[index];
                                return _AnimeCard(
                                  item: item,
                                  entry: widget.getEntry(item.id),
                                  onTap: () => _openDetail(item),
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}

class MyListPage extends StatelessWidget {
  final List<SavedAnimeEntry> library;
  final int gridColumns;
  final SavedAnimeEntry? Function(int id) getEntry;
  final Future<void> Function(SavedAnimeEntry entry) onUpsertEntry;
  final Future<void> Function(int id) onRemoveEntry;

  const MyListPage({
    super.key,
    required this.library,
    required this.gridColumns,
    required this.getEntry,
    required this.onUpsertEntry,
    required this.onRemoveEntry,
  });

  Widget _buildListGrid(BuildContext context, List<SavedAnimeEntry> entries) {
    if (entries.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Aún no tienes animes en esta categoría.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white60),
          ),
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 100),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: gridColumns,
        childAspectRatio: 0.66,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final entry = entries[index];
        return _AnimeCard(
          item: entry.item,
          entry: entry,
          showEpisodeBadge: true,
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => AnimeDetailPage(
                  item: entry.item,
                  getEntry: getEntry,
                  onUpsertEntry: onUpsertEntry,
                  onRemoveEntry: onRemoveEntry,
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final watching =
        library.where((e) => e.listStatus == 'watching').toList();
    final plan = library.where((e) => e.listStatus == 'plan').toList();
    final completed =
        library.where((e) => e.listStatus == 'completed').toList();

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text(
            'Mi Lista',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          bottom: TabBar(
            indicatorColor: kAccentColor,
            labelColor: kAccentColor,
            unselectedLabelColor: Colors.white60,
            tabs: [
              Tab(text: 'Viendo (${watching.length})'),
              Tab(text: 'Pendiente (${plan.length})'),
              Tab(text: 'Completado (${completed.length})'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildListGrid(context, watching),
            _buildListGrid(context, plan),
            _buildListGrid(context, completed),
          ],
        ),
      ),
    );
  }
}

class SettingsPage extends StatelessWidget {
  final List<SavedAnimeEntry> library;
  final int gridColumns;
  final Future<void> Function(int cols) onGridColumnsChanged;
  final Future<void> Function() onClearLibrary;

  const SettingsPage({
    super.key,
    required this.library,
    required this.gridColumns,
    required this.onGridColumnsChanged,
    required this.onClearLibrary,
  });

  @override
  Widget build(BuildContext context) {
    final watching = library.where((e) => e.listStatus == 'watching').length;
    final plan = library.where((e) => e.listStatus == 'plan').length;
    final completed = library.where((e) => e.listStatus == 'completed').length;
    final totalEps =
        library.fold<int>(0, (sum, e) => sum + e.watchedEpisodes);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Ajustes',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: kSurfaceColor,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Tu resumen',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _stat('Viendo', watching),
                    _stat('Pendiente', plan),
                    _stat('Listos', completed),
                    _stat('Episodios', totalEps),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: kSurfaceColor,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Columnas del catálogo',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 2, label: Text('2 columnas')),
                    ButtonSegment(value: 3, label: Text('3 columnas')),
                  ],
                  selected: {gridColumns},
                  onSelectionChanged: (set) => onGridColumnsChanged(set.first),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          ListTile(
            tileColor: kSurfaceColor,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            leading: const Icon(Icons.delete_outline, color: kAccentColor),
            title: const Text('Limpiar Mi Lista'),
            subtitle: const Text('Elimina todos los animes guardados'),
            onTap: library.isEmpty
                ? null
                : () async {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('¿Limpiar Mi Lista?'),
                        content: const Text(
                          'Se borrarán todos los animes guardados y el progreso de capítulos.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('Cancelar'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('Borrar todo'),
                          ),
                        ],
                      ),
                    );
                    if (confirm == true) {
                      await onClearLibrary();
                    }
                  },
          ),
          const SizedBox(height: 20),
          const Center(
            child: Text(
              'Mi Anime v2.0.0\nDatos obtenidos de AniList GraphQL',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white54, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stat(String label, int value) {
    return Column(
      children: [
        Text(
          value.toString(),
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: kAccentColor,
          ),
        ),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(fontSize: 11, color: Colors.white70)),
      ],
    );
  }
}

class _AnimeCard extends StatelessWidget {
  final AnimeItem item;
  final SavedAnimeEntry? entry;
  final bool showEpisodeBadge;
  final VoidCallback onTap;

  const _AnimeCard({
    required this.item,
    required this.entry,
    this.showEpisodeBadge = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Ink(
        decoration: BoxDecoration(
          color: kSurfaceColor,
          borderRadius: BorderRadius.circular(14),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (item.imageUrl.isNotEmpty)
                Image.network(
                  item.imageUrl,
                  fit: BoxFit.cover,
                  loadingBuilder: (context, child, progress) {
                    if (progress == null) return child;
                    return const Center(
                      child: CircularProgressIndicator(strokeWidth: 2),
                    );
                  },
                  errorBuilder: (_, __, ___) => const Center(
                    child: Icon(Icons.broken_image_outlined, size: 32),
                  ),
                )
              else
                const Center(child: Icon(Icons.movie_outlined, size: 32)),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0.5, 1.0],
                    colors: [
                      Colors.transparent,
                      Color.fromARGB(235, 10, 12, 18),
                    ],
                  ),
                ),
              ),
              Positioned(
                top: 6,
                left: 6,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color.fromARGB(195, 15, 17, 26),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.star,
                          color: Color(0xFFFFC857), size: 12),
                      const SizedBox(width: 2),
                      Text(
                        item.score > 0 ? item.score.toStringAsFixed(1) : 'N/A',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (entry != null)
                Positioned(
                  top: 6,
                  right: 6,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    decoration: BoxDecoration(
                      color: kAccentColor,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: showEpisodeBadge
                        ? Text(
                            '${entry!.watchedEpisodes}/${item.episodes ?? '?'}',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.bookmark,
                            size: 13, color: Colors.white),
                  ),
                ),
              Positioned(
                left: 8,
                right: 8,
                bottom: 8,
                child: Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                    height: 1.2,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AnimeDetailPage extends StatefulWidget {
  final AnimeItem item;
  final SavedAnimeEntry? Function(int id) getEntry;
  final Future<void> Function(SavedAnimeEntry entry) onUpsertEntry;
  final Future<void> Function(int id) onRemoveEntry;

  const AnimeDetailPage({
    super.key,
    required this.item,
    required this.getEntry,
    required this.onUpsertEntry,
    required this.onRemoveEntry,
  });

  @override
  State<AnimeDetailPage> createState() => _AnimeDetailPageState();
}

class _AnimeDetailPageState extends State<AnimeDetailPage> {
  Future<void> _openTrailer() async {
    final rawUrl = widget.item.trailerUrl;
    if (rawUrl == null || rawUrl.isEmpty) return;
    final uri = Uri.tryParse(rawUrl);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _setStatus(String status) async {
    final existing = widget.getEntry(widget.item.id);
    if (existing != null && existing.listStatus == status) {
      await widget.onRemoveEntry(widget.item.id);
    } else {
      final newEps = (status == 'completed' && widget.item.episodes != null)
          ? widget.item.episodes!
          : (existing?.watchedEpisodes ?? 0);
      await widget.onUpsertEntry(
        SavedAnimeEntry(
          item: widget.item,
          listStatus: status,
          watchedEpisodes: newEps,
        ),
      );
    }
    if (mounted) setState(() {});
  }

  Future<void> _changeEpisode(int delta) async {
    final existing = widget.getEntry(widget.item.id);
    final current = existing?.watchedEpisodes ?? 0;
    final maxEps = widget.item.episodes;
    var next = current + delta;
    if (next < 0) next = 0;
    if (maxEps != null && next > maxEps) next = maxEps;

    final nextStatus = (maxEps != null && next >= maxEps)
        ? 'completed'
        : (existing?.listStatus ?? 'watching');

    await widget.onUpsertEntry(
      SavedAnimeEntry(
        item: widget.item,
        listStatus: nextStatus,
        watchedEpisodes: next,
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final entry = widget.getEntry(item.id);
    final headerImg =
        item.bannerUrl.isNotEmpty ? item.bannerUrl : item.imageUrl;

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 210,
            pinned: true,
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  if (headerImg.isNotEmpty)
                    Image.network(
                      headerImg,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) =>
                          Container(color: kSurfaceColor),
                    )
                  else
                    Container(color: kSurfaceColor),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [0.25, 1.0],
                        colors: [
                          Color.fromARGB(100, 0, 0, 0),
                          kBgColor,
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 36),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: SizedBox(
                          width: 112,
                          height: 162,
                          child: item.imageUrl.isNotEmpty
                              ? Image.network(item.imageUrl, fit: BoxFit.cover)
                              : Container(color: kSurfaceColor),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.title,
                              style: const TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Puntuación: ${item.score > 0 ? item.score.toStringAsFixed(1) : 'N/A'} ⭐',
                              style: const TextStyle(color: Colors.white70),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Estado: ${item.status}',
                              style: const TextStyle(color: Colors.white70),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Episodios: ${item.episodes ?? 'En curso / N/A'}',
                              style: const TextStyle(color: Colors.white70),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Guardar en Mi Lista',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Viendo'),
                        selected: entry?.listStatus == 'watching',
                        onSelected: (_) => _setStatus('watching'),
                      ),
                      ChoiceChip(
                        label: const Text('Pendiente'),
                        selected: entry?.listStatus == 'plan',
                        onSelected: (_) => _setStatus('plan'),
                      ),
                      ChoiceChip(
                        label: const Text('Completado'),
                        selected: entry?.listStatus == 'completed',
                        onSelected: (_) => _setStatus('completed'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: kSurfaceColor,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Episodios vistos',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        IconButton.filledTonal(
                          onPressed: () => _changeEpisode(-1),
                          icon: const Icon(Icons.remove),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: Text(
                            '${entry?.watchedEpisodes ?? 0} / ${item.episodes ?? '?'}',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        IconButton.filled(
                          onPressed: () => _changeEpisode(1),
                          icon: const Icon(Icons.add),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (item.genres.isNotEmpty) ...[
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: item.genres
                          .map((g) => Chip(
                                label: Text(AnimeItem.translateGenre(g)),
                                visualDensity: VisualDensity.compact,
                              ))
                          .toList(),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (item.trailerUrl != null &&
                      item.trailerUrl!.isNotEmpty) ...[
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _openTrailer,
                        icon: const Icon(Icons.play_circle_outline),
                        label: const Text('Ver tráiler oficial'),
                      ),
                    ),
                    const SizedBox(height: 18),
                  ],
                  const Text(
                    'Sinopsis',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    item.synopsis,
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.5,
                      color: Colors.white70,
                    ),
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
