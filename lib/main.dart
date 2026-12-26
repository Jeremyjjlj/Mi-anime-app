import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MiAnimeApp());
}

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
        scaffoldBackgroundColor: const Color(0xFF0F111A),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFFF4D6D),
          brightness: Brightness.dark,
          surface: const Color(0xFF1A1D2B),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF0F111A),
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
    required this.score,
    required this.synopsis,
    required this.status,
    required this.episodes,
    required this.genres,
    required this.trailerUrl,
  });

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

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  static const _favStorageKey = 'favorites_v2';
  int _selectedIndex = 0;
  List<AnimeItem> _favorites = [];

  @override
  void initState() {
    super.initState();
    _loadFavorites();
  }

  Future<void> _loadFavorites() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_favStorageKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      final items = decoded
          .map((e) => AnimeItem.fromMap(e as Map<String, dynamic>))
          .toList();
      if (mounted) setState(() => _favorites = items);
    } catch (_) {}
  }

  Future<void> _saveFavorites() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _favStorageKey,
      jsonEncode(_favorites.map((e) => e.toMap()).toList()),
    );
  }

  bool _isFavorite(int id) => _favorites.any((a) => a.id == id);

  Future<void> _toggleFavorite(AnimeItem item) async {
    setState(() {
      if (_isFavorite(item.id)) {
        _favorites.removeWhere((a) => a.id == item.id);
      } else {
        _favorites.insert(0, item);
      }
    });
    await _saveFavorites();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          ExplorePage(
            isFavorite: _isFavorite,
            onToggleFavorite: _toggleFavorite,
          ),
          FavoritesPage(
            favorites: _favorites,
            isFavorite: _isFavorite,
            onToggleFavorite: _toggleFavorite,
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: const Color(0xFF151824),
        selectedIndex: _selectedIndex,
        onDestinationSelected: (i) => setState(() => _selectedIndex = i),
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.explore_outlined),
            selectedIcon: Icon(Icons.explore),
            label: 'Inicio',
          ),
          NavigationDestination(
            icon: const Icon(Icons.bookmark_outline),
            selectedIcon: const Icon(Icons.bookmark),
            label: 'Mi Lista (${_favorites.length})',
          ),
        ],
      ),
    );
  }
}

class GenreFilter {
  final String label;
  final String? aniListGenre;
  const GenreFilter(this.label, this.aniListGenre);
}

class ExplorePage extends StatefulWidget {
  final bool Function(int id) isFavorite;
  final Future<void> Function(AnimeItem item) onToggleFavorite;

  const ExplorePage({
    super.key,
    required this.isFavorite,
    required this.onToggleFavorite,
  });

  @override
  State<ExplorePage> createState() => _ExplorePageState();
}

class _ExplorePageState extends State<ExplorePage> {
  static const List<GenreFilter> _genres = [
    GenreFilter('En emisión', null),
    GenreFilter('Acción', 'Action'),
    GenreFilter('Aventura', 'Adventure'),
    GenreFilter('Fantasía', 'Fantasy'),
    GenreFilter('Comedia', 'Comedy'),
    GenreFilter('Romance', 'Romance'),
    GenreFilter('Misterio', 'Mystery'),
    GenreFilter('Sci-Fi', 'Sci-Fi'),
  ];

  static const String _graphQlQuery = '''
    query (\$page: Int, \$perPage: Int, \$search: String, \$genre: String, \$status: MediaStatus, \$sort: [MediaSort]) {
      Page(page: \$page, perPage: \$perPage) {
        media(type: ANIME, isAdult: false, search: \$search, genre: \$genre, status: \$status, sort: \$sort) {
          id
          title { romaji english }
          coverImage { large extraLarge }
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

  final TextEditingController _searchController = TextEditingController();
  List<AnimeItem> _animes = [];
  int _activeGenreIndex = 0;
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _fetchAnimes();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchAnimes({String? query}) async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final trimmed = (query ?? '').trim();
    final variables = <String, dynamic>{
      'page': 1,
      'perPage': 24,
    };

    if (trimmed.isNotEmpty) {
      variables['search'] = trimmed;
      variables['sort'] = ['POPULARITY_DESC'];
    } else {
      final selectedGenre = _genres[_activeGenreIndex];
      if (selectedGenre.aniListGenre == null) {
        variables['status'] = 'RELEASING';
        variables['sort'] = ['TRENDING_DESC'];
      } else {
        variables['genre'] = selectedGenre.aniListGenre;
        variables['sort'] = ['SCORE_DESC'];
      }
    }

    try {
      final response = await http
          .post(
            Uri.parse('https://graphql.anilist.co'),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode({
              'query': _graphQlQuery,
              'variables': variables,
            }),
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final page = decoded['data']?['Page'] as Map<String, dynamic>?;
        final media = (page?['media'] as List<dynamic>?) ?? [];
        final parsed = media
            .map((e) => AnimeItem.fromAniList(e as Map<String, dynamic>))
            .where((a) => a.id != 0)
            .toList();

        if (mounted) {
          setState(() {
            _animes = parsed;
            _isLoading = false;
          });
        }
      } else {
        throw Exception('HTTP ${response.statusCode}');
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

  void _openDetail(AnimeItem item) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AnimeDetailPage(
          item: item,
          isFavorite: widget.isFavorite,
          onToggleFavorite: widget.onToggleFavorite,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Mi Anime',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
            child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onSubmitted: (v) => _fetchAnimes(query: v),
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
                          _fetchAnimes();
                        },
                      )
                    : null,
                filled: true,
                fillColor: const Color(0xFF1A1D2B),
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              scrollDirection: Axis.horizontal,
              itemCount: _genres.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final g = _genres[index];
                final selected = index == _activeGenreIndex &&
                    _searchController.text.trim().isEmpty;
                return ChoiceChip(
                  label: Text(g.label),
                  selected: selected,
                  onSelected: (_) {
                    _searchController.clear();
                    setState(() => _activeGenreIndex = index);
                    _fetchAnimes();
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
                                onPressed: () =>
                                    _fetchAnimes(query: _searchController.text),
                                icon: const Icon(Icons.refresh),
                                label: const Text('Reintentar'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : _animes.isEmpty
                        ? const Center(
                            child: Text('No se encontraron resultados.'),
                          )
                        : RefreshIndicator(
                            onRefresh: () =>
                                _fetchAnimes(query: _searchController.text),
                            child: GridView.builder(
                              padding: const EdgeInsets.all(14),
                              gridDelegate:
                                  const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                childAspectRatio: 0.66,
                                crossAxisSpacing: 12,
                                mainAxisSpacing: 12,
                              ),
                              itemCount: _animes.length,
                              itemBuilder: (context, index) {
                                final item = _animes[index];
                                return _AnimeCard(
                                  item: item,
                                  isSaved: widget.isFavorite(item.id),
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

class FavoritesPage extends StatelessWidget {
  final List<AnimeItem> favorites;
  final bool Function(int id) isFavorite;
  final Future<void> Function(AnimeItem item) onToggleFavorite;

  const FavoritesPage({
    super.key,
    required this.favorites,
    required this.isFavorite,
    required this.onToggleFavorite,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Mi Lista',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: favorites.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Todavía no has guardado animes.\nToca un título en Inicio y presiona "Guardar".',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70),
                ),
              ),
            )
          : GridView.builder(
              padding: const EdgeInsets.all(14),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                childAspectRatio: 0.66,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
              ),
              itemCount: favorites.length,
              itemBuilder: (context, index) {
                final item = favorites[index];
                return _AnimeCard(
                  item: item,
                  isSaved: true,
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => AnimeDetailPage(
                          item: item,
                          isFavorite: isFavorite,
                          onToggleFavorite: onToggleFavorite,
                        ),
                      ),
                    );
                  },
                );
              },
            ),
    );
  }
}

class _AnimeCard extends StatelessWidget {
  final AnimeItem item;
  final bool isSaved;
  final VoidCallback onTap;

  const _AnimeCard({
    required this.item,
    required this.isSaved,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Ink(
        decoration: BoxDecoration(
          color: const Color(0xFF1A1D2B),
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
                    child: Icon(Icons.broken_image_outlined, size: 36),
                  ),
                )
              else
                const Center(child: Icon(Icons.movie_outlined, size: 36)),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0.5, 1.0],
                    colors: [
                      Colors.transparent,
                      Color.fromARGB(230, 10, 12, 18),
                    ],
                  ),
                ),
              ),
              Positioned(
                top: 8,
                left: 8,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color.fromARGB(195, 15, 17, 26),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.star,
                          color: Color(0xFFFFC857), size: 14),
                      const SizedBox(width: 3),
                      Text(
                        item.score > 0 ? item.score.toStringAsFixed(1) : 'N/A',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (isSaved)
                const Positioned(
                  top: 8,
                  right: 8,
                  child: CircleAvatar(
                    radius: 13,
                    backgroundColor: Color(0xFFFF4D6D),
                    child: Icon(Icons.bookmark, size: 15, color: Colors.white),
                  ),
                ),
              Positioned(
                left: 10,
                right: 10,
                bottom: 10,
                child: Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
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
  final bool Function(int id) isFavorite;
  final Future<void> Function(AnimeItem item) onToggleFavorite;

  const AnimeDetailPage({
    super.key,
    required this.item,
    required this.isFavorite,
    required this.onToggleFavorite,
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

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final saved = widget.isFavorite(item.id);

    return Scaffold(
      appBar: AppBar(
        title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    width: 135,
                    height: 195,
                    child: item.imageUrl.isNotEmpty
                        ? Image.network(item.imageUrl, fit: BoxFit.cover)
                        : Container(
                            color: const Color(0xFF1A1D2B),
                            child: const Icon(Icons.movie_outlined, size: 42),
                          ),
                  ),
                ),
                const SizedBox(width: 16),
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
                      const SizedBox(height: 10),
                      Text(
                        'Puntuación: ${item.score > 0 ? item.score.toStringAsFixed(1) : 'N/A'} ⭐',
                        style: const TextStyle(color: Colors.white70),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Estado: ${item.status}',
                        style: const TextStyle(color: Colors.white70),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Episodios: ${item.episodes ?? 'En curso / N/A'}',
                        style: const TextStyle(color: Colors.white70),
                      ),
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: () async {
                          await widget.onToggleFavorite(item);
                          if (mounted) setState(() {});
                        },
                        icon: Icon(
                          saved ? Icons.bookmark : Icons.bookmark_border,
                        ),
                        label: Text(saved ? 'En Mi Lista' : 'Guardar'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (item.genres.isNotEmpty) ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: item.genres
                    .map((g) => Chip(
                          label: Text(g),
                          visualDensity: VisualDensity.compact,
                        ))
                    .toList(),
              ),
              const SizedBox(height: 16),
            ],
            if (item.trailerUrl != null && item.trailerUrl!.isNotEmpty) ...[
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
    );
  }
}
// FIN DE ARCHIVO
