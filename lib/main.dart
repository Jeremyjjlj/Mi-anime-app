import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MiAnimeApp());
}

const Color kBgColor = Color(0xFF0F111A);
const Color kSurfaceColor = Color(0xFF1A1D2B);

class AccentOption {
  final String name;
  final Color color;
  const AccentOption(this.name, this.color);
}

const List<AccentOption> kAccentOptions = [
  AccentOption('Coral', Color(0xFFFF4D6D)),
  AccentOption('Violeta', Color(0xFF9B5DE5)),
  AccentOption('Cian', Color(0xFF00D4FF)),
  AccentOption('Verde', Color(0xFF10E88A)),
];

class MiAnimeApp extends StatefulWidget {
  const MiAnimeApp({super.key});

  @override
  State<MiAnimeApp> createState() => _MiAnimeAppState();
}

class _MiAnimeAppState extends State<MiAnimeApp> {
  static const _accentKey = 'accent_index_v3';
  int _accentIndex = 0;

  @override
  void initState() {
    super.initState();
    _loadAccent();
  }

  Future<void> _loadAccent() async {
    final prefs = await SharedPreferences.getInstance();
    final idx = prefs.getInt(_accentKey);
    if (idx != null && idx >= 0 && idx < kAccentOptions.length && mounted) {
      setState(() => _accentIndex = idx);
    }
  }

  Future<void> _setAccent(int index) async {
    setState(() => _accentIndex = index);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_accentKey, index);
  }

  @override
  Widget build(BuildContext context) {
    final accent = kAccentOptions[_accentIndex].color;

    return MaterialApp(
      title: 'Mi Anime',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        useMaterial3: true,
        scaffoldBackgroundColor: kBgColor,
        colorScheme: ColorScheme.fromSeed(
          seedColor: accent,
          brightness: Brightness.dark,
          surface: kSurfaceColor,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: kBgColor,
          elevation: 0,
        ),
      ),
      home: MainShell(
        accentIndex: _accentIndex,
        accentColor: accent,
        onAccentChanged: _setAccent,
      ),
    );
  }
}

class NextAiringInfo {
  final int episode;
  final int airingAtUnix;

  const NextAiringInfo({
    required this.episode,
    required this.airingAtUnix,
  });

  String formatCountdown() {
    final nowUnix = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final diff = airingAtUnix - nowUnix;
    if (diff <= 0) return 'Ep. $episode disponible pronto';
    final days = diff ~/ 86400;
    final hours = (diff % 86400) ~/ 3600;
    final mins = (diff % 3600) ~/ 60;
    if (days > 0) return 'Ep. $episode en ${days}d ${hours}h';
    if (hours > 0) return 'Ep. $episode en ${hours}h ${mins}m';
    return 'Ep. $episode en menos de 1h';
  }

  Map<String, dynamic> toMap() => {
        'episode': episode,
        'airing_at': airingAtUnix,
      };

  factory NextAiringInfo.fromMap(Map<String, dynamic> map) => NextAiringInfo(
        episode: (map['episode'] as num?)?.toInt() ?? 0,
        airingAtUnix: (map['airing_at'] as num?)?.toInt() ?? 0,
      );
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
  final NextAiringInfo? nextAiring;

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
    this.nextAiring,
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

    NextAiringInfo? nextAiring;
    final airingJson = json['nextAiringEpisode'] as Map<String, dynamic>?;
    if (airingJson != null &&
        airingJson['episode'] != null &&
        airingJson['airingAt'] != null) {
      nextAiring = NextAiringInfo(
        episode: (airingJson['episode'] as num).toInt(),
        airingAtUnix: (airingJson['airingAt'] as num).toInt(),
      );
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
      nextAiring: nextAiring,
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
        'next_airing': nextAiring?.toMap(),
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
        nextAiring: map['next_airing'] is Map<String, dynamic>
            ? NextAiringInfo.fromMap(
                map['next_airing'] as Map<String, dynamic>,
              )
            : null,
      );
}

class SavedAnimeEntry {
  final AnimeItem item;
  final String listStatus; // 'watching', 'plan', 'completed'
  final int watchedEpisodes;
  final int userRating; // 0 = sin calificar, 1..10
  final String note;

  SavedAnimeEntry({
    required this.item,
    required this.listStatus,
    required this.watchedEpisodes,
    this.userRating = 0,
    this.note = '',
  });

  Map<String, dynamic> toMap() => {
        'item': item.toMap(),
        'list_status': listStatus,
        'watched_episodes': watchedEpisodes,
        'user_rating': userRating,
        'note': note,
      };

  factory SavedAnimeEntry.fromMap(Map<String, dynamic> map) {
    return SavedAnimeEntry(
      item: AnimeItem.fromMap(map['item'] as Map<String, dynamic>),
      listStatus: (map['list_status'] as String?) ?? 'plan',
      watchedEpisodes: (map['watched_episodes'] as num?)?.toInt() ?? 0,
      userRating: (map['user_rating'] as num?)?.toInt() ?? 0,
      note: (map['note'] as String?) ?? '',
    );
  }
}

class AniListPageResult {
  final List<AnimeItem> items;
  final bool hasNextPage;
  AniListPageResult({required this.items, required this.hasNextPage});
}

class AnimeExtrasResult {
  final List<AnimeItem> related;
  final List<AnimeItem> recommendations;
  AnimeExtrasResult({required this.related, required this.recommendations});
}

class CategoryOption {
  final String key;
  final String label;
  final String? genre;
  final String? tag;

  const CategoryOption({
    required this.key,
    required this.label,
    this.genre,
    this.tag,
  });
}

const List<CategoryOption> kExploreCategories = [
  CategoryOption(key: 'all', label: 'Todos'),
  CategoryOption(key: 'action', label: 'Acción', genre: 'Action'),
  CategoryOption(key: 'adventure', label: 'Aventura', genre: 'Adventure'),
  CategoryOption(key: 'fantasy', label: 'Fantasía', genre: 'Fantasy'),
  CategoryOption(key: 'comedy', label: 'Comedia', genre: 'Comedy'),
  CategoryOption(key: 'romance', label: 'Romance', genre: 'Romance'),
  CategoryOption(key: 'isekai', label: 'Isekai', tag: 'Isekai'),
  CategoryOption(key: 'mystery', label: 'Misterio', genre: 'Mystery'),
  CategoryOption(key: 'scifi', label: 'Sci-Fi', genre: 'Sci-Fi'),
  CategoryOption(key: 'drama', label: 'Drama', genre: 'Drama'),
  CategoryOption(
    key: 'supernatural',
    label: 'Sobrenatural',
    genre: 'Supernatural',
  ),
  CategoryOption(key: 'sports', label: 'Deportes', genre: 'Sports'),
  CategoryOption(key: 'horror', label: 'Terror', genre: 'Horror'),
  CategoryOption(key: 'slice', label: 'Recuentos', genre: 'Slice of Life'),
  CategoryOption(key: 'psych', label: 'Psicológico', genre: 'Psychological'),
  CategoryOption(key: 'mecha', label: 'Mecha', genre: 'Mecha'),
];

class AniListService {
  static const String _endpoint = 'https://graphql.anilist.co';

  static const String _listQuery = '''
    query (
      \$page: Int,
      \$perPage: Int,
      \$search: String,
      \$genre: String,
      \$tag: String,
      \$status: MediaStatus,
      \$format: MediaFormat,
      \$seasonYear: Int,
      \$sort: [MediaSort]
    ) {
      Page(page: \$page, perPage: \$perPage) {
        pageInfo { hasNextPage }
        media(
          type: ANIME,
          isAdult: false,
          search: \$search,
          genre: \$genre,
          tag: \$tag,
          status: \$status,
          format: \$format,
          seasonYear: \$seasonYear,
          sort: \$sort
        ) {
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
          nextAiringEpisode { episode airingAt }
        }
      }
    }
  ''';

  static const String _extrasQuery = '''
    query (\$id: Int) {
      Media(id: \$id, type: ANIME) {
        relations {
          edges {
            node {
              id
              type
              isAdult
              title { romaji english }
              coverImage { large extraLarge }
              bannerImage
              averageScore
              description(asHtml: false)
              status
              episodes
              genres
              trailer { id site }
              nextAiringEpisode { episode airingAt }
            }
          }
        }
        recommendations(sort: RATING_DESC, perPage: 12) {
          nodes {
            mediaRecommendation {
              id
              type
              isAdult
              title { romaji english }
              coverImage { large extraLarge }
              bannerImage
              averageScore
              description(asHtml: false)
              status
              episodes
              genres
              trailer { id site }
              nextAiringEpisode { episode airingAt }
            }
          }
        }
      }
    }
  ''';

  static Future<Map<String, dynamic>> _post(
    String query,
    Map<String, dynamic> variables,
  ) async {
    final response = await http
        .post(
          Uri.parse(_endpoint),
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          body: jsonEncode({
            'query': query,
            'variables': variables,
          }),
        )
        .timeout(const Duration(seconds: 15));

    if (response.statusCode != 200) {
      throw Exception('HTTP ${response.statusCode}');
    }
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  static Future<AniListPageResult> fetchAnime({
    required int page,
    int perPage = 24,
    String? search,
    String? genre,
    String? tag,
    String? status,
    String? format,
    int? seasonYear,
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
    if (tag != null && tag.isNotEmpty) {
      variables['tag'] = tag;
    }
    if (status != null && status.isNotEmpty) {
      variables['status'] = status;
    }
    if (format != null && format.isNotEmpty) {
      variables['format'] = format;
    }
    if (seasonYear != null) {
      variables['seasonYear'] = seasonYear;
    }

    final decoded = await _post(_listQuery, variables);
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

  /// Obtiene una portada real representativa para cada categoría en una sola petición.
  static Future<Map<String, String>> fetchCategoryCovers() async {
    final buf = StringBuffer('query {');
    for (final cat in kExploreCategories) {
      final args = <String>[
        'type: ANIME',
        'isAdult: false',
        'sort: [POPULARITY_DESC]',
      ];
      if (cat.genre != null) {
        args.add('genre: "${cat.genre}"');
      }
      if (cat.tag != null) {
        args.add('tag: "${cat.tag}"');
      }
      buf.write(
        '${cat.key}: Media(${args.join(', ')}) { coverImage { large } } ',
      );
    }
    buf.write('}');

    final decoded = await _post(buf.toString(), const {});
    final data = (decoded['data'] as Map<String, dynamic>?) ?? {};
    final covers = <String, String>{};
    for (final cat in kExploreCategories) {
      final media = data[cat.key] as Map<String, dynamic>?;
      final img = media?['coverImage']?['large'] as String?;
      if (img != null && img.isNotEmpty) {
        covers[cat.key] = img;
      }
    }
    return covers;
  }

  static Future<AnimeExtrasResult> fetchExtras(int animeId) async {
    final decoded = await _post(_extrasQuery, {'id': animeId});
    final media = decoded['data']?['Media'] as Map<String, dynamic>?;

    final related = <AnimeItem>[];
    final seenRel = <int>{};
    final edges = (media?['relations']?['edges'] as List<dynamic>?) ?? [];
    for (final rawEdge in edges) {
      final node =
          (rawEdge as Map<String, dynamic>)['node'] as Map<String, dynamic>?;
      if (node == null) continue;
      if (node['type'] != 'ANIME' || node['isAdult'] == true) continue;
      final item = AnimeItem.fromAniList(node);
      if (item.id != 0 && seenRel.add(item.id)) {
        related.add(item);
      }
      if (related.length >= 12) break;
    }

    final recs = <AnimeItem>[];
    final seenRec = <int>{};
    final nodes = (media?['recommendations']?['nodes'] as List<dynamic>?) ?? [];
    for (final rawNode in nodes) {
      final rec = (rawNode as Map<String, dynamic>)['mediaRecommendation']
          as Map<String, dynamic>?;
      if (rec == null) continue;
      if (rec['type'] != 'ANIME' || rec['isAdult'] == true) continue;
      final item = AnimeItem.fromAniList(rec);
      if (item.id != 0 && seenRec.add(item.id)) {
        recs.add(item);
      }
      if (recs.length >= 12) break;
    }

    return AnimeExtrasResult(related: related, recommendations: recs);
  }
}

class TranslationService {
  static const String _cacheKey = 'tx_cache_v3';

  static Future<String?> getCached(int animeId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_cacheKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return map[animeId.toString()] as String?;
    } catch (_) {
      return null;
    }
  }

  static Future<String> translateToSpanish(int animeId, String text) async {
    final cached = await getCached(animeId);
    if (cached != null && cached.isNotEmpty) return cached;

    final uri = Uri.https('translate.googleapis.com', '/translate_a/single', {
      'client': 'gtx',
      'sl': 'en',
      'tl': 'es',
      'dt': 't',
      'q': text,
    });

    final response = await http.get(uri).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw Exception('Error traduciendo (${response.statusCode})');
    }

    final decoded = jsonDecode(response.body) as List<dynamic>;
    final segments = decoded.isNotEmpty ? decoded[0] as List<dynamic> : [];
    final buffer = StringBuffer();
    for (final seg in segments) {
      if (seg is List && seg.isNotEmpty && seg[0] != null) {
        buffer.write(seg[0].toString());
      }
    }
    final translated = buffer.toString().trim();
    if (translated.isEmpty) {
      throw Exception('Respuesta de traducción vacía');
    }

    final prefs = await SharedPreferences.getInstance();
    Map<String, dynamic> cache = {};
    final raw = prefs.getString(_cacheKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        cache = jsonDecode(raw) as Map<String, dynamic>;
      } catch (_) {}
    }
    cache[animeId.toString()] = translated;
    await prefs.setString(_cacheKey, jsonEncode(cache));

    return translated;
  }
}

class MainShell extends StatefulWidget {
  final int accentIndex;
  final Color accentColor;
  final Future<void> Function(int index) onAccentChanged;

  const MainShell({
    super.key,
    required this.accentIndex,
    required this.accentColor,
    required this.onAccentChanged,
  });

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  static const _libraryKey = 'library_v2';
  static const _gridColsKey = 'grid_cols_v2';

  int _selectedIndex = 0; // 0: Inicio, 1: Explorar, 2: Mi Lista, 3: Ajustes
  int _gridColumns = 3;
  bool _menuOpen = false;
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

  String _exportLibraryJson() {
    return jsonEncode(_library.map((e) => e.toMap()).toList());
  }

  Future<int> _importLibraryJson(String rawJson) async {
    final decoded = jsonDecode(rawJson) as List<dynamic>;
    final imported = decoded
        .map((e) => SavedAnimeEntry.fromMap(e as Map<String, dynamic>))
        .where((e) => e.item.id != 0)
        .toList();
    setState(() {
      _library = imported;
    });
    await _saveLibrary();
    return imported.length;
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return Scaffold(
      body: Stack(
        children: [
          IndexedStack(
            index: _selectedIndex,
            children: [
              HomePage(
                library: _library,
                gridColumns: _gridColumns,
                accentColor: widget.accentColor,
                getEntry: _getEntry,
                onUpsertEntry: _upsertEntry,
                onRemoveEntry: _removeEntry,
              ),
              ExplorePage(
                gridColumns: _gridColumns,
                accentColor: widget.accentColor,
                getEntry: _getEntry,
                onUpsertEntry: _upsertEntry,
                onRemoveEntry: _removeEntry,
              ),
              MyListPage(
                library: _library,
                gridColumns: _gridColumns,
                accentColor: widget.accentColor,
                getEntry: _getEntry,
                onUpsertEntry: _upsertEntry,
                onRemoveEntry: _removeEntry,
              ),
              SettingsPage(
                library: _library,
                gridColumns: _gridColumns,
                accentIndex: widget.accentIndex,
                accentColor: widget.accentColor,
                onAccentChanged: widget.onAccentChanged,
                onGridColumnsChanged: _setGridColumns,
                onClearLibrary: _clearLibrary,
                onExportJson: _exportLibraryJson,
                onImportJson: _importLibraryJson,
              ),
            ],
          ),
          IgnorePointer(
            ignoring: !_menuOpen,
            child: AnimatedOpacity(
              opacity: _menuOpen ? 1.0 : 0.0,
              duration: const Duration(milliseconds: 220),
              child: GestureDetector(
                onTap: () => setState(() => _menuOpen = false),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                  child: Container(
                    color: const Color.fromARGB(135, 8, 10, 16),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: bottomInset + 14,
            child: FanRadialMenu(
              isOpen: _menuOpen,
              selectedIndex: _selectedIndex,
              accentColor: widget.accentColor,
              onOpenChanged: (open) => setState(() => _menuOpen = open),
              onSelect: (idx) {
                setState(() {
                  _selectedIndex = idx;
                  _menuOpen = false;
                });
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _FanItemData {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final double angleDeg;
  final int index;

  const _FanItemData({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.angleDeg,
    required this.index,
  });
}

class FanRadialMenu extends StatefulWidget {
  final bool isOpen;
  final int selectedIndex;
  final Color accentColor;
  final ValueChanged<bool> onOpenChanged;
  final ValueChanged<int> onSelect;

  const FanRadialMenu({
    super.key,
    required this.isOpen,
    required this.selectedIndex,
    required this.accentColor,
    required this.onOpenChanged,
    required this.onSelect,
  });

  @override
  State<FanRadialMenu> createState() => _FanRadialMenuState();
}

class _FanRadialMenuState extends State<FanRadialMenu>
    with SingleTickerProviderStateMixin {
  static const List<_FanItemData> _items = [
    _FanItemData(
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
      label: 'Inicio',
      angleDeg: 162,
      index: 0,
    ),
    _FanItemData(
      icon: Icons.explore_outlined,
      activeIcon: Icons.explore,
      label: 'Explorar',
      angleDeg: 116,
      index: 1,
    ),
    _FanItemData(
      icon: Icons.bookmark_outline,
      activeIcon: Icons.bookmark,
      label: 'Mi Lista',
      angleDeg: 64,
      index: 2,
    ),
    _FanItemData(
      icon: Icons.settings_outlined,
      activeIcon: Icons.settings,
      label: 'Ajustes',
      angleDeg: 18,
      index: 3,
    ),
  ];

  late final AnimationController _controller;
  Timer? _autoHideTimer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
  }

  @override
  void didUpdateWidget(covariant FanRadialMenu oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen != oldWidget.isOpen) {
      if (widget.isOpen) {
        _controller.forward(from: _controller.value);
        _restartTimer();
      } else {
        _autoHideTimer?.cancel();
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _autoHideTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _restartTimer() {
    _autoHideTimer?.cancel();
    _autoHideTimer = Timer(const Duration(seconds: 5), () {
      if (mounted && widget.isOpen) {
        widget.onOpenChanged(false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    const double radius = 114;
    const double boxHeight = 188;

    return SizedBox(
      height: boxHeight,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return Stack(
            alignment: Alignment.bottomCenter,
            clipBehavior: Clip.none,
            children: [
              for (int i = 0; i < _items.length; i++)
                _buildRadialButton(_items[i], i, radius),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: GestureDetector(
                  onTap: () => widget.onOpenChanged(!widget.isOpen),
                  child: Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: widget.accentColor,
                      boxShadow: [
                        BoxShadow(
                          color: widget.accentColor.withAlpha(140),
                          blurRadius: 18,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: Transform.rotate(
                      angle: _controller.value * (math.pi / 4),
                      child: const Icon(
                        Icons.grid_view_rounded,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildRadialButton(_FanItemData data, int order, double radius) {
    final start = order * 0.09;
    final end = (start + 0.72).clamp(0.0, 1.0);
    final curved = CurvedAnimation(
      parent: _controller,
      curve: Interval(start, end, curve: Curves.easeOutBack),
      reverseCurve: Interval(0.0, 0.85, curve: Curves.easeInCubic),
    );

    final progress = curved.value;
    final rad = data.angleDeg * (math.pi / 180.0);
    final dx = math.cos(rad) * radius * progress;
    final dy = math.sin(rad) * radius * progress;
    final opacity = progress.clamp(0.0, 1.0);
    final selected = widget.selectedIndex == data.index;

    return Positioned(
      bottom: 4 + dy,
      child: Transform.translate(
        offset: Offset(dx, 0),
        child: Transform.scale(
          scale: (0.35 + 0.65 * progress).clamp(0.0, 1.2),
          child: Opacity(
            opacity: opacity,
            child: IgnorePointer(
              ignoring: !widget.isOpen,
              child: GestureDetector(
                onTap: () => widget.onSelect(data.index),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: selected
                            ? widget.accentColor.withAlpha(235)
                            : const Color.fromARGB(215, 28, 32, 48),
                        border: Border.all(
                          color: selected
                              ? Colors.white.withAlpha(180)
                              : Colors.white.withAlpha(75),
                          width: 1.2,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color.fromARGB(130, 0, 0, 0),
                            blurRadius: 12,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Icon(
                        selected ? data.activeIcon : data.icon,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color.fromARGB(190, 12, 14, 22),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        data.label,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight:
                              selected ? FontWeight.bold : FontWeight.w500,
                          color: selected ? Colors.white : Colors.white70,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class HomePage extends StatefulWidget {
  final List<SavedAnimeEntry> library;
  final int gridColumns;
  final Color accentColor;
  final SavedAnimeEntry? Function(int id) getEntry;
  final Future<void> Function(SavedAnimeEntry entry) onUpsertEntry;
  final Future<void> Function(int id) onRemoveEntry;

  const HomePage({
    super.key,
    required this.library,
    required this.gridColumns,
    required this.accentColor,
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
  Timer? _autoSlideTimer;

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
    _autoSlideTimer?.cancel();
    _scrollController.dispose();
    _bannerController.dispose();
    super.dispose();
  }

  void _startAutoSlide() {
    _autoSlideTimer?.cancel();
    if (_featured.length <= 1) return;
    _autoSlideTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted || !_bannerController.hasClients || _featured.isEmpty) {
        return;
      }
      final next = (_bannerIndex + 1) % _featured.length;
      _bannerController.animateToPage(
        next,
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeOutCubic,
      );
    });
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
      _bannerIndex = 0;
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
        _startAutoSlide();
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

  void _openDetail(AnimeItem item, String heroTag) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AnimeDetailPage(
          item: item,
          heroTag: heroTag,
          accentColor: widget.accentColor,
          getEntry: widget.getEntry,
          onUpsertEntry: widget.onUpsertEntry,
          onRemoveEntry: widget.onRemoveEntry,
        ),
      ),
    );
  }

  Future<void> _quickIncrement(SavedAnimeEntry entry) async {
    final maxEps = entry.item.episodes;
    var next = entry.watchedEpisodes + 1;
    if (maxEps != null && next > maxEps) next = maxEps;
    final nextStatus =
        (maxEps != null && next >= maxEps) ? 'completed' : entry.listStatus;
    await widget.onUpsertEntry(
      SavedAnimeEntry(
        item: entry.item,
        listStatus: nextStatus,
        watchedEpisodes: next,
        userRating: entry.userRating,
        note: entry.note,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final watchingList =
        widget.library.where((e) => e.listStatus == 'watching').toList();

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Text(
              'MI',
              style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1),
            ),
            Text(
              'ANIME',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                letterSpacing: 1,
                color: widget.accentColor,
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
                                  onPageChanged: (i) {
                                    setState(() => _bannerIndex = i);
                                    _startAutoSlide();
                                  },
                                  itemBuilder: (context, index) {
                                    final item = _featured[index];
                                    final heroTag = 'banner_${item.id}';
                                    final img = item.bannerUrl.isNotEmpty
                                        ? item.bannerUrl
                                        : item.imageUrl;
                                    return Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                      ),
                                      child: GestureDetector(
                                        onTap: () => _openDetail(item, heroTag),
                                        child: ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(18),
                                          child: Stack(
                                            fit: StackFit.expand,
                                            children: [
                                              Hero(
                                                tag: heroTag,
                                                child: img.isNotEmpty
                                                    ? Image.network(
                                                        img,
                                                        fit: BoxFit.cover,
                                                        errorBuilder:
                                                            (_, __, ___) =>
                                                                Container(
                                                          color: kSurfaceColor,
                                                        ),
                                                      )
                                                    : Container(
                                                        color: kSurfaceColor,
                                                      ),
                                              ),
                                              const DecoratedBox(
                                                decoration: BoxDecoration(
                                                  gradient: LinearGradient(
                                                    begin: Alignment.topCenter,
                                                    end: Alignment.bottomCenter,
                                                    stops: [0.3, 1.0],
                                                    colors: [
                                                      Colors.transparent,
                                                      Color.fromARGB(
                                                        235,
                                                        10,
                                                        12,
                                                        18,
                                                      ),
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
                                                        color:
                                                            widget.accentColor,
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
                                                          color: Colors.white,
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
                                      horizontal: 3,
                                    ),
                                    width: i == _bannerIndex ? 18 : 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      color: i == _bannerIndex
                                          ? widget.accentColor
                                          : Colors.white24,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (watchingList.isNotEmpty)
                        SliverToBoxAdapter(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(
                                padding: EdgeInsets.fromLTRB(16, 18, 16, 10),
                                child: Text(
                                  'Continuar viendo',
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              SizedBox(
                                height: 92,
                                child: ListView.separated(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                  ),
                                  scrollDirection: Axis.horizontal,
                                  itemCount: watchingList.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(width: 10),
                                  itemBuilder: (context, index) {
                                    final entry = watchingList[index];
                                    final tag = 'cont_${entry.item.id}_$index';
                                    final maxEps = entry.item.episodes;
                                    final pct = (maxEps != null && maxEps > 0)
                                        ? (entry.watchedEpisodes / maxEps)
                                            .clamp(0.0, 1.0)
                                        : 0.0;
                                    return GestureDetector(
                                      onTap: () => _openDetail(entry.item, tag),
                                      child: Container(
                                        width: 252,
                                        padding: const EdgeInsets.all(8),
                                        decoration: BoxDecoration(
                                          color: kSurfaceColor,
                                          borderRadius:
                                              BorderRadius.circular(14),
                                        ),
                                        child: Row(
                                          children: [
                                            ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              child: SizedBox(
                                                width: 54,
                                                height: 76,
                                                child: Hero(
                                                  tag: tag,
                                                  child: entry.item.imageUrl
                                                          .isNotEmpty
                                                      ? Image.network(
                                                          entry.item.imageUrl,
                                                          fit: BoxFit.cover,
                                                        )
                                                      : Container(
                                                          color: kBgColor,
                                                        ),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  Text(
                                                    entry.item.title,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      fontSize: 13,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    'Ep. ${entry.watchedEpisodes} / ${maxEps ?? '?'}',
                                                    style: const TextStyle(
                                                      fontSize: 11,
                                                      color: Colors.white70,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 6),
                                                  ClipRRect(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      4,
                                                    ),
                                                    child:
                                                        LinearProgressIndicator(
                                                      value: pct,
                                                      minHeight: 4,
                                                      backgroundColor:
                                                          Colors.white12,
                                                      color: widget.accentColor,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            IconButton.filledTonal(
                                              tooltip: 'Sumar +1 episodio',
                                              onPressed: () =>
                                                  _quickIncrement(entry),
                                              icon: const Icon(
                                                Icons.plus_one,
                                                size: 18,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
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
                              final heroTag = 'home_${item.id}_$index';
                              return _AnimeCard(
                                item: item,
                                heroTag: heroTag,
                                accentColor: widget.accentColor,
                                entry: widget.getEntry(item.id),
                                onTap: () => _openDetail(item, heroTag),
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
                          padding: const EdgeInsets.only(top: 18, bottom: 108),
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

class _FilterOption {
  final String label;
  final String? value;
  const _FilterOption(this.label, this.value);
}

class ExplorePage extends StatefulWidget {
  final int gridColumns;
  final Color accentColor;
  final SavedAnimeEntry? Function(int id) getEntry;
  final Future<void> Function(SavedAnimeEntry entry) onUpsertEntry;
  final Future<void> Function(int id) onRemoveEntry;

  const ExplorePage({
    super.key,
    required this.gridColumns,
    required this.accentColor,
    required this.getEntry,
    required this.onUpsertEntry,
    required this.onRemoveEntry,
  });

  @override
  State<ExplorePage> createState() => _ExplorePageState();
}

class _ExplorePageState extends State<ExplorePage> {
  static const List<_FilterOption> _sorts = [
    _FilterOption('Mejor puntuación', 'SCORE_DESC'),
    _FilterOption('Tendencia', 'TRENDING_DESC'),
    _FilterOption('Más populares', 'POPULARITY_DESC'),
    _FilterOption('Más recientes', 'START_DATE_DESC'),
  ];

  static const List<_FilterOption> _formats = [
    _FilterOption('Todos', null),
    _FilterOption('TV', 'TV'),
    _FilterOption('Película', 'MOVIE'),
    _FilterOption('OVA', 'OVA'),
    _FilterOption('Especial', 'SPECIAL'),
  ];

  static const List<_FilterOption> _statuses = [
    _FilterOption('Todos', null),
    _FilterOption('En emisión', 'RELEASING'),
    _FilterOption('Finalizado', 'FINISHED'),
    _FilterOption('Próximamente', 'NOT_YET_RELEASED'),
  ];

  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  List<AnimeItem> _items = [];
  Map<String, String> _categoryCovers = {};
  int _categoryIndex = 0;
  int _sortIndex = 0;
  int _formatIndex = 0;
  int _statusIndex = 0;
  int? _selectedYear;

  int _page = 1;
  bool _hasNextPage = true;
  bool _isLoading = true;
  bool _isLoadingMore = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadCategoryCovers();
    _fetchFirstPage();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadCategoryCovers() async {
    try {
      final covers = await AniListService.fetchCategoryCovers();
      if (mounted && covers.isNotEmpty) {
        setState(() => _categoryCovers = covers);
      }
    } catch (_) {
      // Si falla, las burbujas muestran ícono/color limpio.
    }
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

  bool get _hasActiveFilters =>
      _formatIndex != 0 || _statusIndex != 0 || _selectedYear != null;

  Future<void> _fetchFirstPage() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _page = 1;
    });
    try {
      final query = _searchController.text.trim();
      final cat = kExploreCategories[_categoryIndex];
      final result = await AniListService.fetchAnime(
        page: 1,
        perPage: 24,
        search: query.isNotEmpty ? query : null,
        genre: cat.genre,
        tag: cat.tag,
        format: _formats[_formatIndex].value,
        status: _statuses[_statusIndex].value,
        seasonYear: _selectedYear,
        sort: [_sorts[_sortIndex].value ?? 'SCORE_DESC'],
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
      final cat = kExploreCategories[_categoryIndex];
      final result = await AniListService.fetchAnime(
        page: nextPage,
        perPage: 24,
        search: query.isNotEmpty ? query : null,
        genre: cat.genre,
        tag: cat.tag,
        format: _formats[_formatIndex].value,
        status: _statuses[_statusIndex].value,
        seasonYear: _selectedYear,
        sort: [_sorts[_sortIndex].value ?? 'SCORE_DESC'],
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

  void _openFiltersSheet() {
    int tmpSort = _sortIndex;
    int tmpFormat = _formatIndex;
    int tmpStatus = _statusIndex;
    int? tmpYear = _selectedYear;
    final years = List<int>.generate(12, (i) => DateTime.now().year - i);

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: kSurfaceColor,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Filtros avanzados',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            setSheetState(() {
                              tmpSort = 0;
                              tmpFormat = 0;
                              tmpStatus = 0;
                              tmpYear = null;
                            });
                          },
                          child: const Text('Limpiar'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Ordenar por',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: List.generate(_sorts.length, (i) {
                        return ChoiceChip(
                          label: Text(_sorts[i].label),
                          selected: tmpSort == i,
                          onSelected: (_) => setSheetState(() => tmpSort = i),
                        );
                      }),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Formato',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: List.generate(_formats.length, (i) {
                        return ChoiceChip(
                          label: Text(_formats[i].label),
                          selected: tmpFormat == i,
                          onSelected: (_) => setSheetState(() => tmpFormat = i),
                        );
                      }),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Estado',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: List.generate(_statuses.length, (i) {
                        return ChoiceChip(
                          label: Text(_statuses[i].label),
                          selected: tmpStatus == i,
                          onSelected: (_) => setSheetState(() => tmpStatus = i),
                        );
                      }),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Año',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 38,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: const Text('Cualquiera'),
                              selected: tmpYear == null,
                              onSelected: (_) =>
                                  setSheetState(() => tmpYear = null),
                            ),
                          ),
                          ...years.map(
                            (y) => Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(y.toString()),
                                selected: tmpYear == y,
                                onSelected: (_) =>
                                    setSheetState(() => tmpYear = y),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          setState(() {
                            _sortIndex = tmpSort;
                            _formatIndex = tmpFormat;
                            _statusIndex = tmpStatus;
                            _selectedYear = tmpYear;
                          });
                          _fetchFirstPage();
                        },
                        child: const Text('Aplicar filtros'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _openDetail(AnimeItem item, String heroTag) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AnimeDetailPage(
          item: item,
          heroTag: heroTag,
          accentColor: widget.accentColor,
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
          style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900),
        ),
      ),
      body: Column(
        children: [
          // Burbujas circulares de categorías con portada real del anime correspondiente
          SizedBox(
            height: 102,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              scrollDirection: Axis.horizontal,
              itemCount: kExploreCategories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final cat = kExploreCategories[index];
                final selected = index == _categoryIndex;
                final coverUrl = _categoryCovers[cat.key];

                return GestureDetector(
                  onTap: () {
                    setState(() => _categoryIndex = index);
                    _fetchFirstPage();
                  },
                  child: SizedBox(
                    width: 68,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          width: 64,
                          height: 64,
                          padding: EdgeInsets.all(selected ? 2.5 : 1.5),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: selected
                                  ? widget.accentColor
                                  : Colors.white24,
                              width: selected ? 2.2 : 1.0,
                            ),
                            boxShadow: selected
                                ? [
                                    BoxShadow(
                                      color: widget.accentColor.withAlpha(110),
                                      blurRadius: 10,
                                      spreadRadius: 1,
                                    ),
                                  ]
                                : null,
                          ),
                          child: ClipOval(
                            child: coverUrl != null && coverUrl.isNotEmpty
                                ? Image.network(
                                    coverUrl,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => Container(
                                      color: kSurfaceColor,
                                      child: const Icon(
                                        Icons.category_outlined,
                                        size: 22,
                                        color: Colors.white54,
                                      ),
                                    ),
                                  )
                                : Container(
                                    color: kSurfaceColor,
                                    child: Icon(
                                      Icons.auto_awesome_outlined,
                                      size: 22,
                                      color: selected
                                          ? widget.accentColor
                                          : Colors.white54,
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          cat.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight:
                                selected ? FontWeight.bold : FontWeight.w500,
                            color:
                                selected ? widget.accentColor : Colors.white70,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          // Barra de búsqueda debajo de las burbujas + botón de filtros avanzados
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 2, 14, 10),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _fetchFirstPage(),
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Título, estudio o personaje...',
                      prefixIcon: Icon(Icons.search, color: widget.accentColor),
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close, size: 18),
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
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide(
                          color: Colors.white.withAlpha(35),
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide(
                          color: Colors.white.withAlpha(35),
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide(
                          color: widget.accentColor,
                          width: 1.4,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  borderRadius: BorderRadius.circular(24),
                  onTap: _openFiltersSheet,
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _hasActiveFilters
                          ? widget.accentColor
                          : kSurfaceColor,
                      border: Border.all(
                        color: _hasActiveFilters
                            ? widget.accentColor
                            : Colors.white.withAlpha(35),
                      ),
                    ),
                    child: Icon(
                      Icons.tune_rounded,
                      color: _hasActiveFilters ? Colors.white : Colors.white70,
                      size: 21,
                    ),
                  ),
                ),
              ],
            ),
          ),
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
                                  const EdgeInsets.fromLTRB(14, 4, 14, 108),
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
                                      strokeWidth: 2,
                                    ),
                                  );
                                }
                                final item = _items[index];
                                final heroTag = 'explore_${item.id}_$index';
                                return _AnimeCard(
                                  item: item,
                                  heroTag: heroTag,
                                  accentColor: widget.accentColor,
                                  entry: widget.getEntry(item.id),
                                  onTap: () => _openDetail(item, heroTag),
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
  final Color accentColor;
  final SavedAnimeEntry? Function(int id) getEntry;
  final Future<void> Function(SavedAnimeEntry entry) onUpsertEntry;
  final Future<void> Function(int id) onRemoveEntry;

  const MyListPage({
    super.key,
    required this.library,
    required this.gridColumns,
    required this.accentColor,
    required this.getEntry,
    required this.onUpsertEntry,
    required this.onRemoveEntry,
  });

  Widget _buildListGrid(
    BuildContext context,
    List<SavedAnimeEntry> entries,
    String prefix,
  ) {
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
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 108),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: gridColumns,
        childAspectRatio: 0.66,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final entry = entries[index];
        final heroTag = 'list_${prefix}_${entry.item.id}_$index';
        return _AnimeCard(
          item: entry.item,
          heroTag: heroTag,
          accentColor: accentColor,
          entry: entry,
          showEpisodeBadge: true,
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => AnimeDetailPage(
                  item: entry.item,
                  heroTag: heroTag,
                  accentColor: accentColor,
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
            indicatorColor: accentColor,
            labelColor: accentColor,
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
            _buildListGrid(context, watching, 'w'),
            _buildListGrid(context, plan, 'p'),
            _buildListGrid(context, completed, 'c'),
          ],
        ),
      ),
    );
  }
}

class SettingsPage extends StatelessWidget {
  final List<SavedAnimeEntry> library;
  final int gridColumns;
  final int accentIndex;
  final Color accentColor;
  final Future<void> Function(int index) onAccentChanged;
  final Future<void> Function(int cols) onGridColumnsChanged;
  final Future<void> Function() onClearLibrary;
  final String Function() onExportJson;
  final Future<int> Function(String rawJson) onImportJson;

  const SettingsPage({
    super.key,
    required this.library,
    required this.gridColumns,
    required this.accentIndex,
    required this.accentColor,
    required this.onAccentChanged,
    required this.onGridColumnsChanged,
    required this.onClearLibrary,
    required this.onExportJson,
    required this.onImportJson,
  });

  Future<void> _showExportDialog(BuildContext context) async {
    final jsonText = onExportJson();
    await Clipboard.setData(ClipboardData(text: jsonText));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Respaldo JSON copiado al portapapeles.'),
      ),
    );
  }

  Future<void> _showImportDialog(BuildContext context) async {
    final controller = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Importar respaldo JSON'),
        content: TextField(
          controller: controller,
          maxLines: 6,
          decoration: const InputDecoration(
            hintText: 'Pega aquí tu respaldo JSON...',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () async {
              try {
                final count = await onImportJson(controller.text.trim());
                if (ctx.mounted) Navigator.pop(ctx);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Se restauraron $count animes.'),
                    ),
                  );
                }
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('El texto pegado no es un respaldo válido.'),
                    ),
                  );
                }
              }
            },
            child: const Text('Restaurar'),
          ),
        ],
      ),
    );
    controller.dispose();
  }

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
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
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
                  'Tema de acento',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: List.generate(kAccentOptions.length, (i) {
                    final opt = kAccentOptions[i];
                    final selected = i == accentIndex;
                    return GestureDetector(
                      onTap: () => onAccentChanged(i),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: opt.color,
                              border: Border.all(
                                color: selected
                                    ? Colors.white
                                    : Colors.transparent,
                                width: 2.5,
                              ),
                              boxShadow: selected
                                  ? [
                                      BoxShadow(
                                        color: opt.color.withAlpha(150),
                                        blurRadius: 12,
                                        spreadRadius: 1,
                                      ),
                                    ]
                                  : null,
                            ),
                            child: selected
                                ? const Icon(
                                    Icons.check,
                                    color: Colors.white,
                                    size: 22,
                                  )
                                : null,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            opt.name,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: selected
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                              color: selected ? opt.color : Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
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
          Container(
            decoration: BoxDecoration(
              color: kSurfaceColor,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                ListTile(
                  leading: Icon(Icons.upload_outlined, color: accentColor),
                  title: const Text('Exportar respaldo'),
                  subtitle: const Text('Copia Mi Lista en JSON al portapapeles'),
                  onTap: library.isEmpty
                      ? null
                      : () => _showExportDialog(context),
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                ListTile(
                  leading: Icon(Icons.download_outlined, color: accentColor),
                  title: const Text('Importar respaldo'),
                  subtitle: const Text('Restaura tu lista desde un JSON'),
                  onTap: () => _showImportDialog(context),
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
            leading: Icon(Icons.delete_outline, color: accentColor),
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
                          'Se borrarán todos los animes guardados, notas y progreso de capítulos.',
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
              'Mi Anime v4.0.0\nDatos obtenidos de AniList GraphQL',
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
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: accentColor,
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
  final String heroTag;
  final Color accentColor;
  final SavedAnimeEntry? entry;
  final bool showEpisodeBadge;
  final VoidCallback onTap;

  const _AnimeCard({
    required this.item,
    required this.heroTag,
    required this.accentColor,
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
              Hero(
                tag: heroTag,
                child: item.imageUrl.isNotEmpty
                    ? Image.network(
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
                    : const Center(child: Icon(Icons.movie_outlined, size: 32)),
              ),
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
                      color: accentColor,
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
  final String heroTag;
  final Color accentColor;
  final SavedAnimeEntry? Function(int id) getEntry;
  final Future<void> Function(SavedAnimeEntry entry) onUpsertEntry;
  final Future<void> Function(int id) onRemoveEntry;

  const AnimeDetailPage({
    super.key,
    required this.item,
    required this.heroTag,
    required this.accentColor,
    required this.getEntry,
    required this.onUpsertEntry,
    required this.onRemoveEntry,
  });

  @override
  State<AnimeDetailPage> createState() => _AnimeDetailPageState();
}

class _AnimeDetailPageState extends State<AnimeDetailPage> {
  final TextEditingController _noteController = TextEditingController();

  String? _translatedSynopsis;
  bool _showTranslated = false;
  bool _isTranslating = false;
  String? _translationError;

  List<AnimeItem> _related = [];
  List<AnimeItem> _recommendations = [];
  bool _loadingExtras = true;

  @override
  void initState() {
    super.initState();
    final existing = widget.getEntry(widget.item.id);
    if (existing != null && existing.note.isNotEmpty) {
      _noteController.text = existing.note;
    }
    _loadExtras();
    _checkCachedTranslation();
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _checkCachedTranslation() async {
    final cached = await TranslationService.getCached(widget.item.id);
    if (cached != null && cached.isNotEmpty && mounted) {
      setState(() => _translatedSynopsis = cached);
    }
  }

  Future<void> _loadExtras() async {
    try {
      final result = await AniListService.fetchExtras(widget.item.id);
      if (mounted) {
        setState(() {
          _related = result.related;
          _recommendations = result.recommendations;
          _loadingExtras = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingExtras = false);
    }
  }

  Future<void> _toggleTranslate() async {
    if (_translatedSynopsis != null) {
      setState(() => _showTranslated = !_showTranslated);
      return;
    }
    setState(() {
      _isTranslating = true;
      _translationError = null;
    });
    try {
      final tx = await TranslationService.translateToSpanish(
        widget.item.id,
        widget.item.synopsis,
      );
      if (mounted) {
        setState(() {
          _translatedSynopsis = tx;
          _showTranslated = true;
          _isTranslating = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isTranslating = false;
          _translationError = 'No se pudo traducir ahora. Inténtalo de nuevo.';
        });
      }
    }
  }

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
          userRating: existing?.userRating ?? 0,
          note: existing?.note ?? _noteController.text.trim(),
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
        userRating: existing?.userRating ?? 0,
        note: existing?.note ?? _noteController.text.trim(),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _setUserRating(int rating) async {
    final existing = widget.getEntry(widget.item.id);
    await widget.onUpsertEntry(
      SavedAnimeEntry(
        item: widget.item,
        listStatus: existing?.listStatus ?? 'plan',
        watchedEpisodes: existing?.watchedEpisodes ?? 0,
        userRating: (existing?.userRating == rating) ? 0 : rating,
        note: existing?.note ?? _noteController.text.trim(),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _saveNote() async {
    final existing = widget.getEntry(widget.item.id);
    await widget.onUpsertEntry(
      SavedAnimeEntry(
        item: widget.item,
        listStatus: existing?.listStatus ?? 'plan',
        watchedEpisodes: existing?.watchedEpisodes ?? 0,
        userRating: existing?.userRating ?? 0,
        note: _noteController.text.trim(),
      ),
    );
    if (mounted) {
      FocusScope.of(context).unfocus();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nota guardada.')),
      );
    }
  }

  Widget _buildMiniRow(String title, List<AnimeItem> list, String prefix) {
    if (list.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 22),
        Text(
          title,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 178,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final other = list[index];
              final tag = '${prefix}_${widget.item.id}_${other.id}_$index';
              return SizedBox(
                width: 112,
                child: _AnimeCard(
                  item: other,
                  heroTag: tag,
                  accentColor: widget.accentColor,
                  entry: widget.getEntry(other.id),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => AnimeDetailPage(
                          item: other,
                          heroTag: tag,
                          accentColor: widget.accentColor,
                          getEntry: widget.getEntry,
                          onUpsertEntry: widget.onUpsertEntry,
                          onRemoveEntry: widget.onRemoveEntry,
                        ),
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final entry = widget.getEntry(item.id);
    final headerImg =
        item.bannerUrl.isNotEmpty ? item.bannerUrl : item.imageUrl;
    final synopsisText = (_showTranslated && _translatedSynopsis != null)
        ? _translatedSynopsis!
        : item.synopsis;
    final maxEps = item.episodes;
    final watched = entry?.watchedEpisodes ?? 0;
    final double progressVal =
        (maxEps != null && maxEps > 0) ? (watched / maxEps).clamp(0.0, 1.0) : 0.0;
    final userRating = entry?.userRating ?? 0;

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 215,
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
                          Color.fromARGB(105, 0, 0, 0),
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
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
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
                          child: Hero(
                            tag: widget.heroTag,
                            child: item.imageUrl.isNotEmpty
                                ? Image.network(item.imageUrl, fit: BoxFit.cover)
                                : Container(color: kSurfaceColor),
                          ),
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
                            if (item.nextAiring != null) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: widget.accentColor,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  item.nextAiring!.formatCountdown(),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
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
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: kSurfaceColor,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      children: [
                        Row(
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
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              child: Text(
                                '$watched / ${maxEps ?? '?'}',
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
                        if (maxEps != null && maxEps > 0) ...[
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: progressVal,
                              minHeight: 6,
                              backgroundColor: Colors.white12,
                              color: widget.accentColor,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: kSurfaceColor,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          userRating > 0
                              ? 'Tu puntuación: $userRating / 10'
                              : 'Tu puntuación personal',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          height: 36,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: 10,
                            separatorBuilder: (_, __) =>
                                const SizedBox(width: 6),
                            itemBuilder: (_, i) {
                              final scoreVal = i + 1;
                              final selected = userRating == scoreVal;
                              return GestureDetector(
                                onTap: () => _setUserRating(scoreVal),
                                child: Container(
                                  width: 34,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? widget.accentColor
                                        : kBgColor,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: selected
                                          ? widget.accentColor
                                          : Colors.white24,
                                    ),
                                  ),
                                  child: Text(
                                    '$scoreVal',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: selected
                                          ? Colors.white
                                          : Colors.white70,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _noteController,
                          maxLines: 2,
                          decoration: InputDecoration(
                            hintText: 'Añade una nota personal...',
                            filled: true,
                            fillColor: kBgColor,
                            contentPadding: const EdgeInsets.all(10),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide.none,
                            ),
                            suffixIcon: IconButton(
                              tooltip: 'Guardar nota',
                              onPressed: _saveNote,
                              icon: Icon(
                                Icons.save_outlined,
                                color: widget.accentColor,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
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
                    const SizedBox(height: 14),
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
                    const SizedBox(height: 12),
                  ],
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _isTranslating ? null : _toggleTranslate,
                      icon: _isTranslating
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.translate),
                      label: Text(
                        _isTranslating
                            ? 'Traduciendo...'
                            : (_showTranslated
                                ? 'Ver sinopsis original'
                                : 'Traducir sinopsis'),
                      ),
                    ),
                  ),
                  if (_translationError != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      _translationError!,
                      style: TextStyle(color: widget.accentColor, fontSize: 12),
                    ),
                  ],
                  const SizedBox(height: 16),
                  const Text(
                    'Sinopsis',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    synopsisText,
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.5,
                      color: Colors.white70,
                    ),
                  ),
                  if (_loadingExtras)
                    const Padding(
                      padding: EdgeInsets.only(top: 24),
                      child: Center(
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  else ...[
                    _buildMiniRow('Relacionados', _related, 'rel'),
                    _buildMiniRow('Te puede gustar', _recommendations, 'rec'),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}