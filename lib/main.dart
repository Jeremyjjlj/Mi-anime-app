import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

const String kAppVersionFallback = '5.2.5';
const String kGithubRepo = 'Jeremyjjlj/Mi-anime-app';
const String kAiWorkerUrl = 'https://mi-anime-ia.jeremylopez527.workers.dev/';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MiAnimeApp());
}

const Color kBgColor = Color(0xFF0F111A);
const Color kSurfaceColor = Color(0xFF1A1D2B);
const Color kSurfaceLight = Color(0xFF23273A);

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

class RankTier {
  final String name;
  final int minEpisodes;
  final int? maxEpisodes;

  const RankTier(this.name, this.minEpisodes, this.maxEpisodes);
}

const List<RankTier> kRankTiers = [
  RankTier('Novato', 0, 20),
  RankTier('Aldeano', 21, 60),
  RankTier('Aprendiz', 61, 150),
  RankTier('Aventurero', 151, 300),
  RankTier('Guerrero', 301, 600),
  RankTier('Veterano', 601, 1000),
  RankTier('Élite', 1001, 1600),
  RankTier('Maestro', 1601, 2500),
  RankTier('Leyenda', 2501, 4000),
  RankTier('Deidad Otaku', 4001, null),
];

class RankStatus {
  final RankTier current;
  final RankTier? next;
  final double progress;
  final int remainingToNext;

  const RankStatus({
    required this.current,
    required this.next,
    required this.progress,
    required this.remainingToNext,
  });

  static RankStatus compute(int totalEpisodes) {
    int idx = 0;
    for (int i = 0; i < kRankTiers.length; i++) {
      final tier = kRankTiers[i];
      if (totalEpisodes >= tier.minEpisodes) {
        idx = i;
      }
    }
    final current = kRankTiers[idx];
    if (idx >= kRankTiers.length - 1) {
      return RankStatus(
        current: current,
        next: null,
        progress: 1.0,
        remainingToNext: 0,
      );
    }
    final next = kRankTiers[idx + 1];
    final span = (next.minEpisodes - current.minEpisodes).clamp(1, 999999);
    final done = (totalEpisodes - current.minEpisodes).clamp(0, span);
    return RankStatus(
      current: current,
      next: next,
      progress: (done / span).clamp(0.03, 1.0),
      remainingToNext: (next.minEpisodes - totalEpisodes).clamp(0, 999999),
    );
  }
}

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
      title: 'Grizzly',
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
      home: GrizzlySplashGate(
        child: MainShell(
          accentIndex: _accentIndex,
          accentColor: accent,
          onAccentChanged: _setAccent,
        ),
      ),
    );
  }
}

class _NeonRingPainter extends CustomPainter {
  final double progress;
  final double glow;

  const _NeonRingPainter({required this.progress, required this.glow});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final baseRadius = size.width * 0.42;
    final rect = Rect.fromCircle(center: center, radius: baseRadius);

    // Outer subtle expanding pulse ring
    final pulseRadius = baseRadius + (progress * 18);
    final pulsePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..shader = const SweepGradient(
        colors: [
          Color(0xFFFF4D6D),
          Color(0xFF00D4FF),
          Color(0xFFFF4D6D),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: pulseRadius))
      ..color = Colors.white.withAlpha(((1.0 - progress) * 140 * glow).round().clamp(0, 255));
    canvas.drawCircle(center, pulseRadius, pulsePaint);

    // Main rotating neon gradient halo
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 4.0 + glow * 8.0)
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: math.pi * 2,
        transform: GradientRotation(progress * math.pi * 2),
        colors: [
          const Color(0xFFFF4D6D).withAlpha((220 * glow).round().clamp(0, 255)),
          const Color(0xFF9B5DE5).withAlpha((180 * glow).round().clamp(0, 255)),
          const Color(0xFF00D4FF).withAlpha((220 * glow).round().clamp(0, 255)),
          const Color(0xFFFF4D6D).withAlpha((220 * glow).round().clamp(0, 255)),
        ],
      ).createShader(rect);
    canvas.drawCircle(center, baseRadius, ringPaint);

    // Crisp inner neon edge
    final sharpPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: math.pi * 2,
        transform: GradientRotation(progress * math.pi * 2),
        colors: [
          const Color(0xFFFF4D6D).withAlpha((255 * glow).round().clamp(0, 255)),
          const Color(0xFF00D4FF).withAlpha((255 * glow).round().clamp(0, 255)),
          const Color(0xFFFF4D6D).withAlpha((255 * glow).round().clamp(0, 255)),
        ],
      ).createShader(rect);
    canvas.drawCircle(center, baseRadius, sharpPaint);
  }

  @override
  bool shouldRepaint(covariant _NeonRingPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.glow != glow;
}

class GrizzlySplashGate extends StatefulWidget {
  final Widget child;
  const GrizzlySplashGate({super.key, required this.child});

  @override
  State<GrizzlySplashGate> createState() => _GrizzlySplashGateState();
}

class _GrizzlySplashGateState extends State<GrizzlySplashGate>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _showSplash = true;
  bool _fadingOut = false;
  bool _mountChild = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3800),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() => _fadingOut = true);
          Future.delayed(const Duration(milliseconds: 620), () {
            if (mounted) {
              setState(() => _showSplash = false);
            }
          });
        }
      });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(milliseconds: 180), () {
        if (!mounted) return;
        _controller.forward();
      });
      // Montar el catálogo mientras brilla el logo para que entre instantáneo
      Future.delayed(const Duration(milliseconds: 900), () {
        if (!mounted) return;
        setState(() => _mountChild = true);
      });
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        if (_mountChild) widget.child else const ColoredBox(color: kBgColor),
        if (_showSplash)
          Positioned.fill(
            child: IgnorePointer(
              ignoring: _fadingOut,
              child: AnimatedOpacity(
                opacity: _fadingOut ? 0.0 : 1.0,
                duration: const Duration(milliseconds: 600),
                curve: Curves.easeInOut,
                child: Material(
                  color: kBgColor,
                  child: AnimatedBuilder(
                    animation: _controller,
                    builder: (context, _) {
                      final t = _controller.value;
                      // Encendido suave (0-0.25) -> respiración neón lenta (0.25-1.0)
                      final fadeIn = Curves.easeOut.transform((t / 0.25).clamp(0.0, 1.0));
                      final pulse = 0.65 + 0.35 * math.sin(t * math.pi * 3.0);
                      final glow = (fadeIn * pulse).clamp(0.0, 1.0);
                      final textOpacity = Curves.easeOut.transform(
                        ((t - 0.22) / 0.30).clamp(0.0, 1.0),
                      );
                      final logoScale = 0.86 + 0.14 * Curves.easeOutCubic.transform(
                        (t / 0.42).clamp(0.0, 1.0),
                      );
                      final ringProgress = ((t - 0.12) / 0.88).clamp(0.0, 1.0);

                      return Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 270,
                              height: 270,
                              child: CustomPaint(
                                painter: _NeonRingPainter(
                                  progress: ringProgress,
                                  glow: glow,
                                ),
                                child: Center(
                                  child: Transform.scale(
                                    scale: logoScale,
                                    child: Opacity(
                                      opacity: (0.20 + 0.80 * fadeIn).clamp(0.0, 1.0),
                                      child: Container(
                                        width: 186,
                                        height: 186,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          boxShadow: [
                                            BoxShadow(
                                              color: const Color(0xFFFF4D6D)
                                                  .withAlpha((130 * glow).round().clamp(0, 255)),
                                              blurRadius: 42,
                                              spreadRadius: 4,
                                            ),
                                            BoxShadow(
                                              color: const Color(0xFF00D4FF)
                                                  .withAlpha((120 * glow).round().clamp(0, 255)),
                                              blurRadius: 46,
                                              spreadRadius: 4,
                                            ),
                                          ],
                                        ),
                                        child: ClipOval(
                                          child: Transform.scale(
                                            scale: 1.38,
                                            child: Image.asset(
                                              'icon.png',
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, __, ___) => const Center(
                                                child: Icon(
                                                  Icons.pets_rounded,
                                                  size: 84,
                                                  color: Color(0xFFFF4D6D),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 26),
                            Opacity(
                              opacity: textOpacity,
                              child: Column(
                                children: [
                                  const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'GRIZZLY',
                                        style: TextStyle(
                                          decoration: TextDecoration.none,
                                          fontSize: 28,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 3.5,
                                          color: Colors.white,
                                        ),
                                      ),
                                      Text(
                                        ' ANIME',
                                        style: TextStyle(
                                          decoration: TextDecoration.none,
                                          fontSize: 28,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 3.5,
                                          color: Color(0xFFFF4D6D),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'STREAMING APP',
                                    style: TextStyle(
                                      decoration: TextDecoration.none,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      letterSpacing: 5.0,
                                      color: Colors.white.withAlpha(165),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
      ],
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

class CharacterInfo {
  final String name;
  final String imageUrl;
  final String voiceActorName;

  const CharacterInfo({
    required this.name,
    required this.imageUrl,
    required this.voiceActorName,
  });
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

class CustomCollection {
  final String id;
  final String name;
  final List<int> animeIds;

  const CustomCollection({
    required this.id,
    required this.name,
    required this.animeIds,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'anime_ids': animeIds,
      };

  factory CustomCollection.fromMap(Map<String, dynamic> map) => CustomCollection(
        id: (map['id'] as String?) ?? '',
        name: (map['name'] as String?) ?? 'Colección',
        animeIds: ((map['anime_ids'] as List<dynamic>?) ?? [])
            .map((e) => (e as num).toInt())
            .toList(),
      );
}

class AniListPageResult {
  final List<AnimeItem> items;
  final bool hasNextPage;
  AniListPageResult({required this.items, required this.hasNextPage});
}

class AnimeExtrasResult {
  final String studioName;
  final List<CharacterInfo> characters;
  final List<AnimeItem> related;
  final List<AnimeItem> recommendations;

  AnimeExtrasResult({
    required this.studioName,
    required this.characters,
    required this.related,
    required this.recommendations,
  });
}

class AiringSlot {
  final int episode;
  final int airingAtUnix;
  final AnimeItem item;

  const AiringSlot({
    required this.episode,
    required this.airingAtUnix,
    required this.item,
  });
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
        studios(isMain: true) {
          nodes { name }
        }
        characters(role: MAIN, sort: [ROLE, FAVOURITES_DESC], perPage: 8) {
          edges {
            node {
              name { full }
              image { large }
            }
            voiceActors(language: JAPANESE, sort: [RELEVANCE]) {
              name { full }
            }
          }
        }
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

  static const String _scheduleQuery = '''
    query (\$start: Int, \$end: Int) {
      Page(page: 1, perPage: 50) {
        airingSchedules(airingAt_greater: \$start, airingAt_lesser: \$end, sort: TIME) {
          episode
          airingAt
          media {
            id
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
  ''';

  static Future<Map<String, dynamic>> _post(
    String query,
    Map<String, dynamic> variables, {
    int attempt = 0,
  }) async {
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

    if (response.statusCode == 429) {
      if (attempt < 2) {
        final retryHeader = int.tryParse(response.headers['retry-after'] ?? '');
        final waitSec = (retryHeader != null && retryHeader > 0 && retryHeader <= 6)
            ? retryHeader
            : (attempt + 1) * 2;
        await Future.delayed(Duration(seconds: waitSec));
        return _post(query, variables, attempt: attempt + 1);
      }
      throw Exception(
        'AniList recibió demasiadas consultas (HTTP 429). Espera unos segundos y toca Reintentar.',
      );
    }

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
    if (genre != null && genre.isNotEmpty) variables['genre'] = genre;
    if (tag != null && tag.isNotEmpty) variables['tag'] = tag;
    if (status != null && status.isNotEmpty) variables['status'] = status;
    if (format != null && format.isNotEmpty) variables['format'] = format;
    if (seasonYear != null) variables['seasonYear'] = seasonYear;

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

  /// Obtiene portadas únicas (sin repetir el mismo anime) para cada categoría.
  static Future<Map<String, String>> fetchCategoryCovers() async {
    final buf = StringBuffer('query {');
    for (final cat in kExploreCategories) {
      final args = <String>[
        'type: ANIME',
        'isAdult: false',
        'sort: [POPULARITY_DESC]',
      ];
      if (cat.genre != null) args.add('genre: "${cat.genre}"');
      if (cat.tag != null) args.add('tag: "${cat.tag}"');
      buf.write(
        '${cat.key}: Page(page: 1, perPage: 8) { media(${args.join(', ')}) { id coverImage { large } } } ',
      );
    }
    buf.write('}');

    final decoded = await _post(buf.toString(), const {});
    final data = (decoded['data'] as Map<String, dynamic>?) ?? {};
    final covers = <String, String>{};
    final usedIds = <int>{};

    for (final cat in kExploreCategories) {
      final page = data[cat.key] as Map<String, dynamic>?;
      final mediaList = (page?['media'] as List<dynamic>?) ?? [];
      String? chosenUrl;
      for (final raw in mediaList) {
        final m = raw as Map<String, dynamic>;
        final id = (m['id'] as num?)?.toInt() ?? 0;
        final img = m['coverImage']?['large'] as String?;
        if (img != null && img.isNotEmpty && !usedIds.contains(id)) {
          usedIds.add(id);
          chosenUrl = img;
          break;
        }
      }
      if (chosenUrl == null && mediaList.isNotEmpty) {
        final first = mediaList.first as Map<String, dynamic>;
        chosenUrl = first['coverImage']?['large'] as String?;
      }
      if (chosenUrl != null && chosenUrl.isNotEmpty) {
        covers[cat.key] = chosenUrl;
      }
    }
    return covers;
  }

  static Future<AnimeExtrasResult> fetchExtras(int animeId) async {
    final decoded = await _post(_extrasQuery, {'id': animeId});
    final media = decoded['data']?['Media'] as Map<String, dynamic>?;

    String studioName = '';
    final studioNodes = (media?['studios']?['nodes'] as List<dynamic>?) ?? [];
    if (studioNodes.isNotEmpty) {
      studioName =
          ((studioNodes.first as Map<String, dynamic>)['name'] as String?) ??
              '';
    }

    final characters = <CharacterInfo>[];
    final charEdges = (media?['characters']?['edges'] as List<dynamic>?) ?? [];
    for (final rawEdge in charEdges) {
      final edge = rawEdge as Map<String, dynamic>;
      final node = edge['node'] as Map<String, dynamic>?;
      if (node == null) continue;
      final name = (node['name']?['full'] as String?) ?? '';
      final img = (node['image']?['large'] as String?) ?? '';
      final vas = (edge['voiceActors'] as List<dynamic>?) ?? [];
      final vaName = vas.isNotEmpty
          ? (((vas.first as Map<String, dynamic>)['name']?['full'] as String?) ??
              '')
          : '';
      if (name.isNotEmpty) {
        characters.add(
          CharacterInfo(name: name, imageUrl: img, voiceActorName: vaName),
        );
      }
    }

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

    return AnimeExtrasResult(
      studioName: studioName,
      characters: characters,
      related: related,
      recommendations: recs,
    );
  }

  static Future<List<AiringSlot>> fetchWeeklySchedule() async {
    final now = DateTime.now();
    final startOfWeek = DateTime(now.year, now.month, now.day)
        .subtract(Duration(days: now.weekday - 1));
    final endOfWeek = startOfWeek.add(const Duration(days: 7));

    final decoded = await _post(_scheduleQuery, {
      'start': startOfWeek.millisecondsSinceEpoch ~/ 1000,
      'end': endOfWeek.millisecondsSinceEpoch ~/ 1000,
    });

    final schedules =
        (decoded['data']?['Page']?['airingSchedules'] as List<dynamic>?) ?? [];
    final results = <AiringSlot>[];
    for (final raw in schedules) {
      final map = raw as Map<String, dynamic>;
      final media = map['media'] as Map<String, dynamic>?;
      if (media == null || media['isAdult'] == true) continue;
      final item = AnimeItem.fromAniList(media);
      if (item.id == 0) continue;
      results.add(
        AiringSlot(
          episode: (map['episode'] as num?)?.toInt() ?? 0,
          airingAtUnix: (map['airingAt'] as num?)?.toInt() ?? 0,
          item: item,
        ),
      );
    }
    return results;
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
    if (translated.isEmpty) throw Exception('Respuesta vacía');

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

class AppUpdateInfo {
  final String currentVersion;
  final String latestVersion;
  final String tagName;
  final String releaseNotes;
  final String apkUrl;
  final String htmlUrl;

  const AppUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.tagName,
    required this.releaseNotes,
    required this.apkUrl,
    required this.htmlUrl,
  });
}

class AppUpdateService {
  static Future<String> getCurrentVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (info.version.trim().isNotEmpty) return info.version.trim();
    } catch (_) {}
    return kAppVersionFallback;
  }

  static String _cleanVersion(String raw) {
    final cleaned = raw.trim().replaceFirst(RegExp(r'^[vV]'), '');
    return cleaned.split('+').first.split('-').first.trim();
  }

  static int compareVersions(String a, String b) {
    final pa = _cleanVersion(a).split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final pb = _cleanVersion(b).split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final maxLen = math.max(pa.length, pb.length);
    for (int i = 0; i < maxLen; i++) {
      final va = i < pa.length ? pa[i] : 0;
      final vb = i < pb.length ? pb[i] : 0;
      if (va != vb) return va.compareTo(vb);
    }
    return 0;
  }

  static Future<AppUpdateInfo?> checkForUpdate() async {
    final current = await getCurrentVersion();
    final uri = Uri.parse('https://api.github.com/repos/$kGithubRepo/releases/latest');
    final response = await http
        .get(
          uri,
          headers: {
            'Accept': 'application/vnd.github+json',
            'User-Agent': 'MiAnimeApp/$current',
          },
        )
        .timeout(const Duration(seconds: 15));

    if (response.statusCode != 200) {
      throw Exception('HTTP ${response.statusCode}');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final tagName = (data['tag_name'] ?? '').toString().trim();
    if (tagName.isEmpty) return null;

    final latest = _cleanVersion(tagName);
    if (compareVersions(latest, current) <= 0) return null;

    final assets = (data['assets'] as List<dynamic>?) ?? [];
    String apkUrl = '';
    for (final rawAsset in assets) {
      final asset = rawAsset as Map<String, dynamic>;
      final name = (asset['name'] ?? '').toString().toLowerCase();
      final url = (asset['browser_download_url'] ?? '').toString();
      if (name.endsWith('.apk') && url.isNotEmpty) {
        apkUrl = url;
        break;
      }
    }

    return AppUpdateInfo(
      currentVersion: current,
      latestVersion: latest,
      tagName: tagName,
      releaseNotes: (data['body'] ?? 'Mejoras y correcciones generales.').toString().trim(),
      apkUrl: apkUrl,
      htmlUrl: (data['html_url'] ?? 'https://github.com/$kGithubRepo/releases').toString(),
    );
  }

  static Future<void> checkSilentOnStartup(
    BuildContext context,
    Color accentColor,
  ) async {
    try {
      final info = await checkForUpdate();
      if (info != null && context.mounted) {
        await showUpdateDialog(context, info, accentColor);
      }
    } catch (_) {}
  }

  static Future<void> checkInteractive(
    BuildContext context,
    Color accentColor,
  ) async {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Buscando actualizaciones en GitHub...'),
        duration: Duration(seconds: 2),
      ),
    );
    try {
      final info = await checkForUpdate();
      if (!context.mounted) return;
      if (info == null) {
        final current = await getCurrentVersion();
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ya tienes la última versión (v$current).')),
        );
        return;
      }
      await showUpdateDialog(context, info, accentColor);
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo consultar GitHub Releases. Verifica tu conexión o que el repo sea público.'),
        ),
      );
    }
  }

  static Future<void> showUpdateDialog(
    BuildContext context,
    AppUpdateInfo info,
    Color accentColor,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.system_update_rounded, color: accentColor),
            const SizedBox(width: 8),
            const Expanded(child: Text('Nueva actualización')),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: accentColor.withAlpha(35),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'v${info.currentVersion}  →  v${info.latestVersion}',
                  style: TextStyle(
                    color: accentColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                info.releaseNotes.isEmpty
                    ? 'Hay una nueva versión disponible de Grizzly Anime.'
                    : info.releaseNotes,
                style: const TextStyle(fontSize: 13, height: 1.4, color: Colors.white70),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Más tarde'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: accentColor),
            onPressed: () {
              Navigator.pop(ctx);
              if (info.apkUrl.isNotEmpty) {
                downloadAndInstallApk(context, info, accentColor);
              } else {
                launchUrl(Uri.parse(info.htmlUrl), mode: LaunchMode.externalApplication);
              }
            },
            icon: const Icon(Icons.download_rounded, size: 18),
            label: const Text('Actualizar'),
          ),
        ],
      ),
    );
  }

  static Future<void> downloadAndInstallApk(
    BuildContext context,
    AppUpdateInfo info,
    Color accentColor,
  ) async {
    final progress = ValueNotifier<double>(0.0);
    final statusText = ValueNotifier<String>('Conectando con GitHub...');
    bool cancelled = false;
    http.Client? client;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text('Descargando v${info.latestVersion}'),
        content: ValueListenableBuilder<double>(
          valueListenable: progress,
          builder: (_, value, __) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(
                  value: value > 0 && value <= 1 ? value : null,
                  color: accentColor,
                  backgroundColor: Colors.white12,
                  minHeight: 8,
                  borderRadius: BorderRadius.circular(8),
                ),
                const SizedBox(height: 12),
                ValueListenableBuilder<String>(
                  valueListenable: statusText,
                  builder: (_, text, __) => Text(
                    text,
                    style: const TextStyle(fontSize: 12, color: Colors.white70),
                  ),
                ),
              ],
            );
          },
        ),
        actions: [
          TextButton(
            onPressed: () {
              cancelled = true;
              client?.close();
              Navigator.pop(ctx);
            },
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );

    try {
      client = http.Client();
      final req = http.Request('GET', Uri.parse(info.apkUrl));
      final streamed = await client.send(req).timeout(const Duration(seconds: 60));
      if (streamed.statusCode != 200) {
        throw Exception('HTTP ${streamed.statusCode}');
      }

      final total = streamed.contentLength ?? 0;
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/mi_anime_${info.latestVersion}.apk');
      if (await file.exists()) {
        await file.delete();
      }
      final sink = file.openWrite();
      int received = 0;

      await for (final chunk in streamed.stream) {
        if (cancelled) {
          await sink.close();
          if (await file.exists()) await file.delete();
          return;
        }
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          final pct = received / total;
          progress.value = pct;
          final recMb = (received / (1024 * 1024)).toStringAsFixed(1);
          final totMb = (total / (1024 * 1024)).toStringAsFixed(1);
          statusText.value = '$recMb MB / $totMb MB (${(pct * 100).round()}%)';
        } else {
          final recMb = (received / (1024 * 1024)).toStringAsFixed(1);
          statusText.value = 'Descargando... $recMb MB';
        }
      }
      await sink.flush();
      await sink.close();

      if (context.mounted && !cancelled) {
        Navigator.of(context, rootNavigator: true).pop();
        final openResult = await OpenFilex.open(file.path);
        if (openResult.type != ResultType.done && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('APK descargado. Si no se abrió solo: ${openResult.message}'),
            ),
          );
          await launchUrl(Uri.parse(info.htmlUrl), mode: LaunchMode.externalApplication);
        }
      }
    } catch (e) {
      if (context.mounted && !cancelled) {
        Navigator.of(context, rootNavigator: true).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Error al descargar el APK. Abriendo Release en el navegador...'),
          ),
        );
        await launchUrl(Uri.parse(info.htmlUrl), mode: LaunchMode.externalApplication);
      }
    } finally {
      client?.close();
      progress.dispose();
      statusText.dispose();
    }
  }
}

class GeminiAssistantService {
  static Future<String> ask({
    required String apiKey,
    required String prompt,
    required List<SavedAnimeEntry> library,
  }) async {
    final summary = library.take(20).map((e) {
      final rating = e.userRating > 0 ? ', nota ${e.userRating}/10' : '';
      return '${e.item.title} (${e.listStatus}, ${e.watchedEpisodes} ep$rating)';
    }).join('; ');

    final systemText =
        'Eres Grizzly IA, asistente de la app "Grizzly Anime". Responde siempre en español, '
        'claro, breve y útil. Si recomiendas anime, usa títulos conocidos y explica en '
        '1 línea por qué encaja. Mi biblioteca actual: '
        '${summary.isEmpty ? "vacía todavía" : summary}.';

    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=$apiKey',
    );

    final response = await http
        .post(
          uri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'systemInstruction': {
              'parts': [
                {'text': systemText}
              ]
            },
            'contents': [
              {
                'role': 'user',
                'parts': [
                  {'text': prompt}
                ]
              }
            ],
          }),
        )
        .timeout(const Duration(seconds: 25));

    if (response.statusCode != 200) {
      throw Exception('HTTP ${response.statusCode}: revisa tu clave Gemini');
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final candidates = (decoded['candidates'] as List<dynamic>?) ?? [];
    if (candidates.isEmpty) {
      throw Exception('Sin respuesta de Gemini.');
    }
    final parts = (candidates.first['content']?['parts'] as List<dynamic>?) ?? [];
    final text = parts
        .map((p) => (p as Map<String, dynamic>)['text']?.toString() ?? '')
        .join()
        .trim();
    if (text.isEmpty) throw Exception('Respuesta vacía.');
    return text;
  }

  static Future<String> askWorker({
    required String prompt,
    required List<SavedAnimeEntry> library,
    List<Map<String, String>> history = const [],
  }) async {
    final summary = library.take(20).map((e) {
      final rating = e.userRating > 0 ? ', nota ${e.userRating}/10' : '';
      return '${e.item.title} (${e.listStatus}, ${e.watchedEpisodes} ep$rating)';
    }).join('; ');

    final uri = Uri.parse(kAiWorkerUrl);
    final response = await http
        .post(
          uri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'message': prompt,
            'context': summary,
            'history': history,
          }),
        )
        .timeout(const Duration(seconds: 30));

    if (response.statusCode != 200) {
      throw Exception('Worker HTTP ${response.statusCode}');
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final reply = (decoded['reply'] ?? '').toString().trim();
    if (reply.isEmpty) {
      throw Exception('Respuesta vacía del servidor IA.');
    }
    return reply;
  }

  static Future<String> askLocalFallback({
    required String prompt,
    required List<SavedAnimeEntry> library,
  }) async {
    final lower = prompt.toLowerCase();
    final watching = library.where((e) => e.listStatus == 'watching').toList();

    if (lower.contains('viendo') || lower.contains('hoy') || lower.contains('continuar')) {
      if (watching.isNotEmpty) {
        final lines = watching.take(5).map((e) {
          final nextEp = e.watchedEpisodes + 1;
          return '• ${e.item.title} — te toca el ep. $nextEp';
        }).join('\n');
        return 'Según Mi Lista, esto es lo que puedes continuar hoy:\n$lines';
      }
    }

    String? genre;
    if (lower.contains('acción') || lower.contains('accion') || lower.contains('pelea')) {
      genre = 'Action';
    } else if (lower.contains('romance') || lower.contains('amor')) {
      genre = 'Romance';
    } else if (lower.contains('comedia') || lower.contains('risa')) {
      genre = 'Comedy';
    } else if (lower.contains('fantas')) {
      genre = 'Fantasy';
    } else if (lower.contains('terror') || lower.contains('miedo')) {
      genre = 'Horror';
    } else if (lower.contains('deporte') || lower.contains('futbol') || lower.contains('fútbol')) {
      genre = 'Sports';
    } else if (lower.contains('misterio') || lower.contains('suspenso')) {
      genre = 'Mystery';
    }

    final result = await AniListService.fetchAnime(
      page: 1,
      perPage: 5,
      genre: genre,
      sort: const ['SCORE_DESC'],
    );
    if (result.items.isEmpty) {
      return 'No pude encontrar recomendaciones ahora mismo. Intenta en unos segundos.';
    }
    final titles = result.items.map((a) {
      final score = a.score > 0 ? ' (★ ${a.score.toStringAsFixed(1)})' : '';
      return '• ${a.title}$score';
    }).join('\n');
    return 'Aquí tienes recomendaciones destacadas de AniList (modo respaldo):\n$titles';
  }

  static Future<String> askSmart({
    required String apiKey,
    required String prompt,
    required List<SavedAnimeEntry> library,
    List<Map<String, String>> history = const [],
  }) async {
    final trimmedKey = apiKey.trim();
    if (trimmedKey.isNotEmpty) {
      try {
        return await ask(apiKey: trimmedKey, prompt: prompt, library: library);
      } catch (_) {}
    }
    try {
      return await askWorker(prompt: prompt, library: library, history: history);
    } catch (_) {
      return await askLocalFallback(prompt: prompt, library: library);
    }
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
  static const _collectionsKey = 'collections_v5';
  static const _gridColsKey = 'grid_cols_v2';
  static const _geminiKeyStorage = 'gemini_api_key_v5';

  int _selectedIndex = 0; // 0: Inicio, 1: Explorar, 2: Mi Lista, 3: Ajustes
  int _gridColumns = 3;
  bool _menuOpen = false;
  String _geminiApiKey = '';
  List<SavedAnimeEntry> _library = [];
  List<CustomCollection> _collections = [];

  @override
  void initState() {
    super.initState();
    _loadData();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(milliseconds: 1500), () {
        if (mounted) {
          AppUpdateService.checkSilentOnStartup(context, widget.accentColor);
        }
      });
    });
  }

  Future<void> _loadData() async {
    final prefs = await SharedPreferences.getInstance();
    final cols = prefs.getInt(_gridColsKey);
    if (cols == 2 || cols == 3) _gridColumns = cols!;
    _geminiApiKey = prefs.getString(_geminiKeyStorage) ?? '';

    final rawLib = prefs.getString(_libraryKey);
    if (rawLib != null && rawLib.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawLib) as List<dynamic>;
        _library = decoded
            .map((e) => SavedAnimeEntry.fromMap(e as Map<String, dynamic>))
            .toList();
      } catch (_) {}
    }

    final rawCol = prefs.getString(_collectionsKey);
    if (rawCol != null && rawCol.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawCol) as List<dynamic>;
        _collections = decoded
            .map((e) => CustomCollection.fromMap(e as Map<String, dynamic>))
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

  Future<void> _saveCollections() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _collectionsKey,
      jsonEncode(_collections.map((e) => e.toMap()).toList()),
    );
  }

  Future<void> _setGridColumns(int cols) async {
    setState(() => _gridColumns = cols);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_gridColsKey, cols);
  }

  Future<void> _setGeminiApiKey(String key) async {
    setState(() => _geminiApiKey = key.trim());
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_geminiKeyStorage, _geminiApiKey);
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
    setState(() {
      _library.removeWhere((e) => e.item.id == id);
      _collections = _collections
          .map(
            (c) => CustomCollection(
              id: c.id,
              name: c.name,
              animeIds: c.animeIds.where((a) => a != id).toList(),
            ),
          )
          .toList();
    });
    await _saveLibrary();
    await _saveCollections();
  }

  Future<void> _clearLibrary() async {
    setState(() {
      _library.clear();
      _collections = _collections
          .map((c) => CustomCollection(id: c.id, name: c.name, animeIds: []))
          .toList();
    });
    await _saveLibrary();
    await _saveCollections();
  }

  Future<void> _createCollection(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    setState(() {
      _collections.add(
        CustomCollection(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          name: trimmed,
          animeIds: [],
        ),
      );
    });
    await _saveCollections();
  }

  Future<void> _deleteCollection(String colId) async {
    setState(() => _collections.removeWhere((c) => c.id == colId));
    await _saveCollections();
  }

  Future<void> _toggleAnimeInCollection(String colId, int animeId) async {
    setState(() {
      _collections = _collections.map((c) {
        if (c.id != colId) return c;
        final updated = List<int>.from(c.animeIds);
        if (updated.contains(animeId)) {
          updated.remove(animeId);
        } else {
          updated.add(animeId);
        }
        return CustomCollection(id: c.id, name: c.name, animeIds: updated);
      }).toList();
    });
    await _saveCollections();
  }

  String _exportBackupJson() {
    return jsonEncode({
      'version': 5,
      'library': _library.map((e) => e.toMap()).toList(),
      'collections': _collections.map((e) => e.toMap()).toList(),
    });
  }

  Future<int> _importBackupJson(String rawJson) async {
    final decoded = jsonDecode(rawJson);
    List<SavedAnimeEntry> importedLib = [];
    List<CustomCollection> importedCols = [];

    if (decoded is List<dynamic>) {
      // Compatible con respaldos de la v4
      importedLib = decoded
          .map((e) => SavedAnimeEntry.fromMap(e as Map<String, dynamic>))
          .where((e) => e.item.id != 0)
          .toList();
    } else if (decoded is Map<String, dynamic>) {
      final rawLib = (decoded['library'] as List<dynamic>?) ?? [];
      importedLib = rawLib
          .map((e) => SavedAnimeEntry.fromMap(e as Map<String, dynamic>))
          .where((e) => e.item.id != 0)
          .toList();
      final rawCols = (decoded['collections'] as List<dynamic>?) ?? [];
      importedCols = rawCols
          .map((e) => CustomCollection.fromMap(e as Map<String, dynamic>))
          .where((c) => c.id.isNotEmpty)
          .toList();
    } else {
      throw Exception('Formato no válido');
    }

    setState(() {
      _library = importedLib;
      _collections = importedCols;
    });
    await _saveLibrary();
    await _saveCollections();
    return importedLib.length;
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
                collections: _collections,
                gridColumns: _gridColumns,
                accentColor: widget.accentColor,
                geminiApiKey: _geminiApiKey,
                getEntry: _getEntry,
                onUpsertEntry: _upsertEntry,
                onRemoveEntry: _removeEntry,
                onToggleCollection: _toggleAnimeInCollection,
                onCreateCollection: _createCollection,
              ),
              ExplorePage(
                collections: _collections,
                gridColumns: _gridColumns,
                accentColor: widget.accentColor,
                getEntry: _getEntry,
                onUpsertEntry: _upsertEntry,
                onRemoveEntry: _removeEntry,
                onToggleCollection: _toggleAnimeInCollection,
                onCreateCollection: _createCollection,
              ),
              MyListPage(
                library: _library,
                collections: _collections,
                gridColumns: _gridColumns,
                accentColor: widget.accentColor,
                getEntry: _getEntry,
                onUpsertEntry: _upsertEntry,
                onRemoveEntry: _removeEntry,
                onCreateCollection: _createCollection,
                onDeleteCollection: _deleteCollection,
                onToggleCollection: _toggleAnimeInCollection,
              ),
              SettingsPage(
                library: _library,
                gridColumns: _gridColumns,
                accentIndex: widget.accentIndex,
                accentColor: widget.accentColor,
                geminiApiKey: _geminiApiKey,
                onAccentChanged: widget.onAccentChanged,
                onGridColumnsChanged: _setGridColumns,
                onGeminiKeyChanged: _setGeminiApiKey,
                onClearLibrary: _clearLibrary,
                onExportJson: _exportBackupJson,
                onImportJson: _importBackupJson,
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
  final List<CustomCollection> collections;
  final int gridColumns;
  final Color accentColor;
  final String geminiApiKey;
  final SavedAnimeEntry? Function(int id) getEntry;
  final Future<void> Function(SavedAnimeEntry entry) onUpsertEntry;
  final Future<void> Function(int id) onRemoveEntry;
  final Future<void> Function(String colId, int animeId) onToggleCollection;
  final Future<void> Function(String name) onCreateCollection;

  const HomePage({
    super.key,
    required this.library,
    required this.collections,
    required this.gridColumns,
    required this.accentColor,
    required this.geminiApiKey,
    required this.getEntry,
    required this.onUpsertEntry,
    required this.onRemoveEntry,
    required this.onToggleCollection,
    required this.onCreateCollection,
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

  static const _homeCacheKey = 'home_cache_v521';
  static const _homeCacheTsKey = 'home_cache_ts_v521';

  Future<List<AnimeItem>> _readHomeCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_homeCacheKey);
      if (raw == null || raw.isEmpty) return [];
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .map((e) => AnimeItem.fromMap(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveHomeCache(List<AnimeItem> items) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _homeCacheKey,
        jsonEncode(items.map((e) => e.toMap()).toList()),
      );
      await prefs.setInt(_homeCacheTsKey, DateTime.now().millisecondsSinceEpoch);
    } catch (_) {}
  }

  Future<void> _loadInitial({bool forceRefresh = false}) async {
    final cached = await _readHomeCache();
    final prefs = await SharedPreferences.getInstance();
    final lastTs = prefs.getInt(_homeCacheTsKey) ?? 0;
    final ageMs = DateTime.now().millisecondsSinceEpoch - lastTs;
    final isFresh = cached.isNotEmpty && ageMs < const Duration(minutes: 30).inMilliseconds;

    if (cached.isNotEmpty && mounted) {
      setState(() {
        _featured = cached.take(6).toList();
        _airing = cached;
        _hasNextPage = true;
        _isLoading = false;
        _errorMessage = null;
        _page = 1;
        _bannerIndex = 0;
      });
      _startAutoSlide();
      if (isFresh && !forceRefresh) return;
    } else if (mounted) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
        _page = 1;
        _bannerIndex = 0;
      });
    }

    try {
      final result = await AniListService.fetchAnime(
        page: 1,
        perPage: 20,
        status: 'RELEASING',
        sort: const ['TRENDING_DESC'],
      );
      if (result.items.isNotEmpty) {
        await _saveHomeCache(result.items);
      }
      if (mounted) {
        setState(() {
          _featured = result.items.take(6).toList();
          _airing = result.items;
          _hasNextPage = result.hasNextPage;
          _isLoading = false;
          _errorMessage = null;
        });
        _startAutoSlide();
      }
    } catch (e) {
      if (mounted && _airing.isEmpty) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'No se pudo cargar Inicio.\n$e';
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
          collections: widget.collections,
          getEntry: widget.getEntry,
          onUpsertEntry: widget.onUpsertEntry,
          onRemoveEntry: widget.onRemoveEntry,
          onToggleCollection: widget.onToggleCollection,
          onCreateCollection: widget.onCreateCollection,
        ),
      ),
    );
  }

  void _openCalendar() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => WeeklyCalendarPage(
          accentColor: widget.accentColor,
          collections: widget.collections,
          getEntry: widget.getEntry,
          onUpsertEntry: widget.onUpsertEntry,
          onRemoveEntry: widget.onRemoveEntry,
          onToggleCollection: widget.onToggleCollection,
          onCreateCollection: widget.onCreateCollection,
        ),
      ),
    );
  }

  void _openAiAssistant() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AiAssistantPage(
          apiKey: widget.geminiApiKey,
          accentColor: widget.accentColor,
          library: widget.library,
          collections: widget.collections,
          getEntry: widget.getEntry,
          onUpsertEntry: widget.onUpsertEntry,
          onRemoveEntry: widget.onRemoveEntry,
          onToggleCollection: widget.onToggleCollection,
          onCreateCollection: widget.onCreateCollection,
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
              'GRIZZLY',
              style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1),
            ),
            Text(
              ' ANIME',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                letterSpacing: 1,
                color: widget.accentColor,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Calendario semanal',
            onPressed: _openCalendar,
            icon: const Icon(Icons.calendar_month_outlined),
          ),
          IconButton(
            tooltip: 'Asistente IA',
            onPressed: _openAiAssistant,
            icon: Icon(Icons.auto_awesome, color: widget.accentColor),
          ),
        ],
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

class WeeklyCalendarPage extends StatefulWidget {
  final Color accentColor;
  final List<CustomCollection> collections;
  final SavedAnimeEntry? Function(int id) getEntry;
  final Future<void> Function(SavedAnimeEntry entry) onUpsertEntry;
  final Future<void> Function(int id) onRemoveEntry;
  final Future<void> Function(String colId, int animeId) onToggleCollection;
  final Future<void> Function(String name) onCreateCollection;

  const WeeklyCalendarPage({
    super.key,
    required this.accentColor,
    required this.collections,
    required this.getEntry,
    required this.onUpsertEntry,
    required this.onRemoveEntry,
    required this.onToggleCollection,
    required this.onCreateCollection,
  });

  @override
  State<WeeklyCalendarPage> createState() => _WeeklyCalendarPageState();
}

class _WeeklyCalendarPageState extends State<WeeklyCalendarPage> {
  static const _dayLabels = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];
  List<AiringSlot> _slots = [];
  bool _loading = true;
  bool _onlyMyList = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await AniListService.fetchWeeklySchedule();
      if (mounted) {
        setState(() {
          _slots = list;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'No se pudo cargar el calendario.\n$e';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final todayIndex = DateTime.now().weekday - 1;

    return DefaultTabController(
      length: 7,
      initialIndex: todayIndex,
      child: Scaffold(
        appBar: AppBar(
          title: const Text(
            'Estrenos de la semana',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: FilterChip(
                label: const Text(
                  'Solo Mi Lista',
                  style: TextStyle(fontSize: 11),
                ),
                selected: _onlyMyList,
                selectedColor: widget.accentColor.withAlpha(65),
                checkmarkColor: widget.accentColor,
                side: BorderSide(
                  color: _onlyMyList ? widget.accentColor : Colors.white24,
                ),
                visualDensity: VisualDensity.compact,
                onSelected: (v) => setState(() => _onlyMyList = v),
              ),
            ),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            indicatorColor: widget.accentColor,
            labelColor: widget.accentColor,
            unselectedLabelColor: Colors.white60,
            tabs: List.generate(
              7,
              (i) => Tab(text: i == todayIndex ? '${_dayLabels[i]} •' : _dayLabels[i]),
            ),
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_error!, textAlign: TextAlign.center),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            onPressed: _load,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Reintentar'),
                          ),
                        ],
                      ),
                    ),
                  )
                : TabBarView(
                    children: List.generate(7, (dayIdx) {
                      final daySlots = _slots.where((s) {
                        final dt = DateTime.fromMillisecondsSinceEpoch(
                          s.airingAtUnix * 1000,
                        );
                        if (dt.weekday - 1 != dayIdx) return false;
                        if (_onlyMyList && widget.getEntry(s.item.id) == null) {
                          return false;
                        }
                        return true;
                      }).toList();

                      if (daySlots.isEmpty) {
                        return const Center(
                          child: Text(
                            'Sin estrenos registrados para este día.',
                            style: TextStyle(color: Colors.white60),
                          ),
                        );
                      }

                      return ListView.separated(
                        padding: const EdgeInsets.all(14),
                        itemCount: daySlots.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final slot = daySlots[index];
                          final dt = DateTime.fromMillisecondsSinceEpoch(
                            slot.airingAtUnix * 1000,
                          );
                          final hh = dt.hour.toString().padLeft(2, '0');
                          final mm = dt.minute.toString().padLeft(2, '0');
                          final entry = widget.getEntry(slot.item.id);
                          final isWatching = entry?.listStatus == 'watching';
                          final heroTag = 'cal_${slot.item.id}_${dayIdx}_$index';

                          return InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => AnimeDetailPage(
                                    item: slot.item,
                                    heroTag: heroTag,
                                    accentColor: widget.accentColor,
                                    collections: widget.collections,
                                    getEntry: widget.getEntry,
                                    onUpsertEntry: widget.onUpsertEntry,
                                    onRemoveEntry: widget.onRemoveEntry,
                                    onToggleCollection:
                                        widget.onToggleCollection,
                                    onCreateCollection:
                                        widget.onCreateCollection,
                                  ),
                                ),
                              );
                            },
                            child: Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: kSurfaceColor,
                                borderRadius: BorderRadius.circular(14),
                                border: isWatching
                                    ? Border.all(
                                        color: widget.accentColor,
                                        width: 1.4,
                                      )
                                    : null,
                              ),
                              child: Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: SizedBox(
                                      width: 52,
                                      height: 74,
                                      child: Hero(
                                        tag: heroTag,
                                        child: slot.item.imageUrl.isNotEmpty
                                            ? Image.network(
                                                slot.item.imageUrl,
                                                fit: BoxFit.cover,
                                              )
                                            : Container(color: kBgColor),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          slot.item.title,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Row(
                                          children: [
                                            Text(
                                              'Episodio ${slot.episode} • $hh:$mm',
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: Colors.white70,
                                              ),
                                            ),
                                            if (isWatching) ...[
                                              const SizedBox(width: 8),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 6,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: widget.accentColor,
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: const Text(
                                                  'Viendo',
                                                  style: TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      );
                    }),
                  ),
      ),
    );
  }
}

class _ChatMessage {
  final String text;
  final bool isUser;
  const _ChatMessage(this.text, this.isUser);

  Map<String, dynamic> toMap() => {'text': text, 'isUser': isUser};
  factory _ChatMessage.fromMap(Map<String, dynamic> m) => _ChatMessage(
        (m['text'] ?? '').toString(),
        m['isUser'] == true,
      );
}

class AiAssistantPage extends StatefulWidget {
  final String apiKey;
  final Color accentColor;
  final List<SavedAnimeEntry> library;
  final List<CustomCollection> collections;
  final SavedAnimeEntry? Function(int id) getEntry;
  final Future<void> Function(SavedAnimeEntry entry) onUpsertEntry;
  final Future<void> Function(int id) onRemoveEntry;
  final Future<void> Function(String colId, int animeId) onToggleCollection;
  final Future<void> Function(String name) onCreateCollection;

  const AiAssistantPage({
    super.key,
    required this.apiKey,
    required this.accentColor,
    required this.library,
    required this.collections,
    required this.getEntry,
    required this.onUpsertEntry,
    required this.onRemoveEntry,
    required this.onToggleCollection,
    required this.onCreateCollection,
  });

  @override
  State<AiAssistantPage> createState() => _AiAssistantPageState();
}

class _AiAssistantPageState extends State<AiAssistantPage> {
  static const _chatStorageKey = 'ai_chat_history_v52';
  static const _welcomeMsg = _ChatMessage(
    '¡Hola! Soy Grizzly IA. Puedo recomendarte animes según Mi Lista, '
    'adivinar un título si me lo describes o decirte en qué orden ver una saga.',
    false,
  );

  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<_ChatMessage> _messages = [_welcomeMsg];
  bool _sending = false;
  bool _openingAnime = false;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_chatStorageKey);
      if (raw != null && raw.isNotEmpty) {
        final list = jsonDecode(raw) as List<dynamic>;
        final loaded = list
            .map((e) => _ChatMessage.fromMap(e as Map<String, dynamic>))
            .where((m) => m.text.trim().isNotEmpty)
            .toList();
        if (loaded.isNotEmpty && mounted) {
          setState(() {
            _messages
              ..clear()
              ..addAll(loaded);
          });
          _scrollToBottom();
        }
      }
    } catch (_) {}
  }

  Future<void> _saveHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final trimmed = _messages.length > 40
          ? _messages.sublist(_messages.length - 40)
          : _messages;
      await prefs.setString(
        _chatStorageKey,
        jsonEncode(trimmed.map((e) => e.toMap()).toList()),
      );
    } catch (_) {}
  }

  Future<void> _resetChat() async {
    setState(() {
      _messages
        ..clear()
        ..add(_welcomeMsg);
    });
    await _saveHistory();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  List<String> _extractAnimeTitles(String text) {
    final results = <String>[];
    final seen = <String>{};
    final patterns = [
      RegExp(r'\*\*([^*\n]{3,48})\*\*'),
      RegExp(r'"([^"\n]{3,48})"'),
    ];
    for (final p in patterns) {
      for (final m in p.allMatches(text)) {
        final candidate = (m.group(1) ?? '').trim();
        final lower = candidate.toLowerCase();
        if (candidate.length < 3 ||
            lower.contains('grizzly') ||
            lower.contains('mi lista') ||
            lower.startsWith('http') ||
            lower.endsWith(':') ||
            RegExp(r'^\d+[.)]?$').hasMatch(candidate)) {
          continue;
        }
        if (seen.add(lower)) {
          results.add(candidate);
          if (results.length >= 4) return results;
        }
      }
    }
    return results;
  }

  Future<void> _openAnimeByTitle(String title) async {
    if (_openingAnime) return;
    setState(() => _openingAnime = true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Buscando "$title" en AniList...'),
        duration: const Duration(seconds: 2),
      ),
    );
    try {
      final res = await AniListService.fetchAnime(
        page: 1,
        perPage: 1,
        search: title,
        sort: const ['SEARCH_MATCH'],
      );
      if (!mounted) return;
      if (res.items.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No encontré "$title" en AniList.')),
        );
      } else {
        final item = res.items.first;
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => AnimeDetailPage(
              item: item,
              heroTag: 'ai_${item.id}_${DateTime.now().millisecondsSinceEpoch}',
              accentColor: widget.accentColor,
              collections: widget.collections,
              getEntry: widget.getEntry,
              onUpsertEntry: widget.onUpsertEntry,
              onRemoveEntry: widget.onRemoveEntry,
              onToggleCollection: widget.onToggleCollection,
              onCreateCollection: widget.onCreateCollection,
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo abrir la ficha ahora mismo.')),
        );
      }
    } finally {
      if (mounted) setState(() => _openingAnime = false);
    }
  }

  Future<void> _send() async {
    final text = _inputController.text.trim();
    if (text.isEmpty || _sending) return;

    final nonWelcome = _messages.skip(1).toList();
    final histStart = math.max(0, nonWelcome.length - 8);
    final historyPayload = nonWelcome
        .sublist(histStart)
        .map((m) => {
              'role': m.isUser ? 'user' : 'assistant',
              'content': m.text,
            })
        .toList();

    _inputController.clear();
    setState(() {
      _messages.add(_ChatMessage(text, true));
      _sending = true;
    });
    _scrollToBottom();
    await _saveHistory();

    try {
      final reply = await GeminiAssistantService.askSmart(
        apiKey: widget.apiKey.trim(),
        prompt: text,
        library: widget.library,
        history: historyPayload,
      );
      if (mounted) {
        setState(() {
          _messages.add(_ChatMessage(reply, false));
          _sending = false;
        });
        _scrollToBottom();
        await _saveHistory();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _messages.add(
            const _ChatMessage('No pude responder ahora mismo. Intenta de nuevo.', false),
          );
          _sending = false;
        });
        _scrollToBottom();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Icon(Icons.auto_awesome, color: widget.accentColor, size: 20),
            const SizedBox(width: 8),
            const Text(
              'Grizzly IA',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Nueva charla',
            icon: const Icon(Icons.delete_sweep_rounded),
            onPressed: _messages.length <= 1 ? null : _resetChat,
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(14, 6, 14, 0),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: kSurfaceColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: widget.accentColor.withAlpha(90)),
            ),
            child: Row(
              children: [
                Icon(Icons.check_circle_rounded, color: widget.accentColor, size: 15),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.apiKey.trim().isEmpty
                        ? 'IA pública activa • Memoria e historial guardados'
                        : 'Usando tu clave personal de Gemini API',
                    style: const TextStyle(fontSize: 12, color: Colors.white70),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(14),
              itemCount: _messages.length,
              itemBuilder: (context, index) {
                final msg = _messages[index];
                final titles = (!msg.isUser && index > 0)
                    ? _extractAnimeTitles(msg.text)
                    : const <String>[];
                return Align(
                  alignment:
                      msg.isUser ? Alignment.centerRight : Alignment.centerLeft,
                  child: Column(
                    crossAxisAlignment: msg.isUser
                        ? CrossAxisAlignment.end
                        : CrossAxisAlignment.start,
                    children: [
                      Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.of(context).size.width * 0.82,
                        ),
                        decoration: BoxDecoration(
                          color: msg.isUser ? widget.accentColor : kSurfaceColor,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          msg.text,
                          style: const TextStyle(fontSize: 14, height: 1.4),
                        ),
                      ),
                      if (titles.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: titles
                                .map(
                                  (t) => ActionChip(
                                    avatar: Icon(
                                      Icons.open_in_new_rounded,
                                      size: 14,
                                      color: widget.accentColor,
                                    ),
                                    label: Text(
                                      t,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    backgroundColor: kSurfaceLight,
                                    side: BorderSide(
                                      color: widget.accentColor.withAlpha(110),
                                    ),
                                    onPressed: () => _openAnimeByTitle(t),
                                  ),
                                )
                                .toList(),
                          ),
                        )
                      else
                        const SizedBox(height: 6),
                    ],
                  ),
                );
              },
            ),
          ),
          if (_sending)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: LinearProgressIndicator(minHeight: 2),
            ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _inputController,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: InputDecoration(
                        hintText: 'Pregúntame qué anime ver...',
                        filled: true,
                        fillColor: kSurfaceColor,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sending ? null : _send,
                    icon: const Icon(Icons.send_rounded),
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

class _FilterOption {
  final String label;
  final String? value;
  const _FilterOption(this.label, this.value);
}

class ExplorePage extends StatefulWidget {
  final List<CustomCollection> collections;
  final int gridColumns;
  final Color accentColor;
  final SavedAnimeEntry? Function(int id) getEntry;
  final Future<void> Function(SavedAnimeEntry entry) onUpsertEntry;
  final Future<void> Function(int id) onRemoveEntry;
  final Future<void> Function(String colId, int animeId) onToggleCollection;
  final Future<void> Function(String name) onCreateCollection;

  const ExplorePage({
    super.key,
    required this.collections,
    required this.gridColumns,
    required this.accentColor,
    required this.getEntry,
    required this.onUpsertEntry,
    required this.onRemoveEntry,
    required this.onToggleCollection,
    required this.onCreateCollection,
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

  static const _catCacheKey = 'cat_covers_cache_v521';
  static const _catCacheTsKey = 'cat_covers_ts_v521';

  Future<void> _loadCategoryCovers() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_catCacheKey);
      final ts = prefs.getInt(_catCacheTsKey) ?? 0;
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        final cachedMap = decoded.map((k, v) => MapEntry(k, v.toString()));
        if (mounted && cachedMap.isNotEmpty) {
          setState(() => _categoryCovers = cachedMap);
        }
        final ageMs = DateTime.now().millisecondsSinceEpoch - ts;
        if (ageMs < const Duration(hours: 24).inMilliseconds && cachedMap.isNotEmpty) {
          return;
        }
      }
      final covers = await AniListService.fetchCategoryCovers();
      if (covers.isNotEmpty) {
        await prefs.setString(_catCacheKey, jsonEncode(covers));
        await prefs.setInt(_catCacheTsKey, DateTime.now().millisecondsSinceEpoch);
        if (mounted) {
          setState(() => _categoryCovers = covers);
        }
      }
    } catch (_) {}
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

  Future<int?> _pickOption(
    BuildContext context,
    String title,
    List<_FilterOption> options,
    int currentIndex,
  ) {
    return showModalBottomSheet<int>(
      context: context,
      backgroundColor: kSurfaceColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              ...List.generate(options.length, (i) {
                final selected = i == currentIndex;
                return ListTile(
                  title: Text(
                    options[i].label,
                    style: TextStyle(
                      color: selected ? widget.accentColor : Colors.white,
                      fontWeight:
                          selected ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                  trailing: selected
                      ? Icon(Icons.check, color: widget.accentColor)
                      : null,
                  onTap: () => Navigator.pop(ctx, i),
                );
              }),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  Widget _filterNavRow({
    required String title,
    required String value,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        decoration: BoxDecoration(
          color: kSurfaceLight,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Text(
              value,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: widget.accentColor,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(
              Icons.chevron_right_rounded,
              color: Colors.white54,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  void _openFiltersSheet() {
    int tmpSort = _sortIndex;
    int tmpFormat = _formatIndex;
    int tmpStatus = _statusIndex;
    int? tmpYear = _selectedYear;
    final currentYear = DateTime.now().year;
    final yearOptions = <int?>[
      currentYear - 3,
      currentYear - 2,
      null,
      currentYear - 1,
      currentYear,
    ];

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: kSurfaceColor,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final activeChips = <Widget>[
              InputChip(
                label: Text(_sorts[tmpSort].label),
                backgroundColor: kSurfaceLight,
                deleteIcon: const Icon(Icons.close, size: 15),
                onDeleted: tmpSort == 0
                    ? null
                    : () => setSheetState(() => tmpSort = 0),
              ),
              if (tmpFormat != 0)
                InputChip(
                  label: Text(_formats[tmpFormat].label),
                  backgroundColor: kSurfaceLight,
                  deleteIcon: const Icon(Icons.close, size: 15),
                  onDeleted: () => setSheetState(() => tmpFormat = 0),
                ),
              if (tmpStatus != 0)
                InputChip(
                  label: Text(_statuses[tmpStatus].label),
                  backgroundColor: kSurfaceLight,
                  deleteIcon: const Icon(Icons.close, size: 15),
                  onDeleted: () => setSheetState(() => tmpStatus = 0),
                ),
              if (tmpYear != null)
                InputChip(
                  label: Text('$tmpYear'),
                  backgroundColor: kSurfaceLight,
                  deleteIcon: const Icon(Icons.close, size: 15),
                  onDeleted: () => setSheetState(() => tmpYear = null),
                ),
            ];

            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 14),
                        decoration: BoxDecoration(
                          color: Colors.white24,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Filtros',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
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
                          child: Text(
                            'Limpiar',
                            style: TextStyle(
                              color: widget.accentColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _filterNavRow(
                      title: 'Ordenar por',
                      value: _sorts[tmpSort].label,
                      onTap: () async {
                        final picked = await _pickOption(
                          ctx,
                          'Ordenar por',
                          _sorts,
                          tmpSort,
                        );
                        if (picked != null) {
                          setSheetState(() => tmpSort = picked);
                        }
                      },
                    ),
                    _filterNavRow(
                      title: 'Formato',
                      value: _formats[tmpFormat].label,
                      onTap: () async {
                        final picked = await _pickOption(
                          ctx,
                          'Formato',
                          _formats,
                          tmpFormat,
                        );
                        if (picked != null) {
                          setSheetState(() => tmpFormat = picked);
                        }
                      },
                    ),
                    _filterNavRow(
                      title: 'Estado',
                      value: _statuses[tmpStatus].label,
                      onTap: () async {
                        final picked = await _pickOption(
                          ctx,
                          'Estado',
                          _statuses,
                          tmpStatus,
                        );
                        if (picked != null) {
                          setSheetState(() => tmpStatus = picked);
                        }
                      },
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Año',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: yearOptions.map((y) {
                        final selected = tmpYear == y;
                        return Expanded(
                          child: GestureDetector(
                            onTap: () => setSheetState(() => tmpYear = y),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: selected
                                    ? widget.accentColor
                                    : kSurfaceLight,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                y == null ? 'Todos' : '$y',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: selected
                                      ? Colors.white
                                      : Colors.white70,
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Activo ahora',
                      style: TextStyle(fontSize: 12, color: Colors.white60),
                    ),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, runSpacing: 6, children: activeChips),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: widget.accentColor,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(26),
                          ),
                        ),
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
                        child: const Text(
                          'Ver resultados',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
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
          collections: widget.collections,
          getEntry: widget.getEntry,
          onUpsertEntry: widget.onUpsertEntry,
          onRemoveEntry: widget.onRemoveEntry,
          onToggleCollection: widget.onToggleCollection,
          onCreateCollection: widget.onCreateCollection,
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

class MyListPage extends StatefulWidget {
  final List<SavedAnimeEntry> library;
  final List<CustomCollection> collections;
  final int gridColumns;
  final Color accentColor;
  final SavedAnimeEntry? Function(int id) getEntry;
  final Future<void> Function(SavedAnimeEntry entry) onUpsertEntry;
  final Future<void> Function(int id) onRemoveEntry;
  final Future<void> Function(String name) onCreateCollection;
  final Future<void> Function(String colId) onDeleteCollection;
  final Future<void> Function(String colId, int animeId) onToggleCollection;

  const MyListPage({
    super.key,
    required this.library,
    required this.collections,
    required this.gridColumns,
    required this.accentColor,
    required this.getEntry,
    required this.onUpsertEntry,
    required this.onRemoveEntry,
    required this.onCreateCollection,
    required this.onDeleteCollection,
    required this.onToggleCollection,
  });

  @override
  State<MyListPage> createState() => _MyListPageState();
}

class _MyListPageState extends State<MyListPage> {
  final TextEditingController _searchController = TextEditingController();
  String _sortMode = 'recent'; // 'recent', 'rating', 'progress', 'title'

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<SavedAnimeEntry> _filterAndSort(List<SavedAnimeEntry> raw) {
    final q = _searchController.text.trim().toLowerCase();
    final filtered = q.isEmpty
        ? List<SavedAnimeEntry>.from(raw)
        : raw.where((e) => e.item.title.toLowerCase().contains(q)).toList();

    switch (_sortMode) {
      case 'rating':
        filtered.sort((a, b) => b.userRating.compareTo(a.userRating));
        break;
      case 'progress':
        filtered.sort((a, b) => b.watchedEpisodes.compareTo(a.watchedEpisodes));
        break;
      case 'title':
        filtered.sort((a, b) => a.item.title.compareTo(b.item.title));
        break;
      default:
        break;
    }
    return filtered;
  }

  Future<void> _showCreateCollectionDialog() async {
    final ctrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nueva colección'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Ej: Obras maestras, Isekai top...',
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
              await widget.onCreateCollection(ctrl.text);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Crear'),
          ),
        ],
      ),
    );
    ctrl.dispose();
  }

  Widget _buildGrid(List<SavedAnimeEntry> entries, String prefix) {
    final processed = _filterAndSort(entries);
    if (processed.isEmpty) {
      Widget deckCard(double angle, double dx, Color tint, IconData icon) {
        return Transform.translate(
          offset: Offset(dx, 0),
          child: Transform.rotate(
            angle: angle,
            child: Container(
              width: 96,
              height: 136,
              decoration: BoxDecoration(
                color: tint,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: widget.accentColor.withAlpha(80),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withAlpha(110),
                    blurRadius: 16,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Icon(icon, size: 36, color: widget.accentColor.withAlpha(180)),
            ),
          ),
        );
      }

      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(28, 12, 28, 110),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 158,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    deckCard(-0.20, -44, const Color(0xFF1E2235), Icons.movie_filter_rounded),
                    deckCard(0.20, 44, const Color(0xFF1E2235), Icons.auto_awesome_rounded),
                    deckCard(0.0, 0, const Color(0xFF252A40), Icons.play_arrow_rounded),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              const Text(
                'Tu aventura empieza aquí',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              const Text(
                'Guarda animes y aparecerán en esta lista',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Colors.white60),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: 210,
                height: 46,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: widget.accentColor,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ExplorePage(
                          collections: widget.collections,
                          gridColumns: widget.gridColumns,
                          accentColor: widget.accentColor,
                          getEntry: widget.getEntry,
                          onUpsertEntry: widget.onUpsertEntry,
                          onRemoveEntry: widget.onRemoveEntry,
                          onToggleCollection: widget.onToggleCollection,
                          onCreateCollection: widget.onCreateCollection,
                        ),
                      ),
                    );
                  },
                  child: const Text(
                    'Explorar animes',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 108),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: widget.gridColumns,
        childAspectRatio: 0.66,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: processed.length,
      itemBuilder: (context, index) {
        final entry = processed[index];
        final heroTag = 'list_${prefix}_${entry.item.id}_$index';
        return _AnimeCard(
          item: entry.item,
          heroTag: heroTag,
          accentColor: widget.accentColor,
          entry: entry,
          showEpisodeBadge: true,
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => AnimeDetailPage(
                  item: entry.item,
                  heroTag: heroTag,
                  accentColor: widget.accentColor,
                  collections: widget.collections,
                  getEntry: widget.getEntry,
                  onUpsertEntry: widget.onUpsertEntry,
                  onRemoveEntry: widget.onRemoveEntry,
                  onToggleCollection: widget.onToggleCollection,
                  onCreateCollection: widget.onCreateCollection,
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildCollectionsTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 108),
      children: [
        OutlinedButton.icon(
          onPressed: _showCreateCollectionDialog,
          icon: const Icon(Icons.create_new_folder_outlined),
          label: const Text('Crear colección personalizada'),
        ),
        const SizedBox(height: 12),
        if (widget.collections.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Crea carpetas como "Obras maestras" o "Isekai favoritos" y añade animes desde su ficha.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white60),
            ),
          )
        else
          ...widget.collections.map((col) {
            final entries = widget.library
                .where((e) => col.animeIds.contains(e.item.id))
                .toList();
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: kSurfaceColor,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.folder_rounded, color: widget.accentColor),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${col.name} (${entries.length})',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Eliminar colección',
                        icon: const Icon(
                          Icons.delete_outline,
                          color: Colors.white54,
                          size: 20,
                        ),
                        onPressed: () => widget.onDeleteCollection(col.id),
                      ),
                    ],
                  ),
                  if (entries.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text(
                        'Vacía — agrégale animes desde su pantalla de detalle.',
                        style: TextStyle(fontSize: 12, color: Colors.white54),
                      ),
                    )
                  else
                    SizedBox(
                      height: 132,
                      child: ListView.separated(
                        padding: const EdgeInsets.only(top: 8),
                        scrollDirection: Axis.horizontal,
                        itemCount: entries.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (context, idx) {
                          final entry = entries[idx];
                          final tag = 'col_${col.id}_${entry.item.id}_$idx';
                          return SizedBox(
                            width: 86,
                            child: _AnimeCard(
                              item: entry.item,
                              heroTag: tag,
                              accentColor: widget.accentColor,
                              entry: entry,
                              showEpisodeBadge: true,
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => AnimeDetailPage(
                                      item: entry.item,
                                      heroTag: tag,
                                      accentColor: widget.accentColor,
                                      collections: widget.collections,
                                      getEntry: widget.getEntry,
                                      onUpsertEntry: widget.onUpsertEntry,
                                      onRemoveEntry: widget.onRemoveEntry,
                                      onToggleCollection:
                                          widget.onToggleCollection,
                                      onCreateCollection:
                                          widget.onCreateCollection,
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
              ),
            );
          }),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final watching =
        widget.library.where((e) => e.listStatus == 'watching').toList();
    final plan = widget.library.where((e) => e.listStatus == 'plan').toList();
    final completed =
        widget.library.where((e) => e.listStatus == 'completed').toList();

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text(
            'Mi Lista',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
          ),
          actions: [
            PopupMenuButton<String>(
              icon: const Icon(Icons.sort_rounded),
              tooltip: 'Ordenar Mi Lista',
              onSelected: (v) => setState(() => _sortMode = v),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'recent',
                  child: Text(
                    'Recientes',
                    style: TextStyle(
                      color: _sortMode == 'recent' ? widget.accentColor : null,
                    ),
                  ),
                ),
                PopupMenuItem(
                  value: 'rating',
                  child: Text(
                    'Mi puntuación',
                    style: TextStyle(
                      color: _sortMode == 'rating' ? widget.accentColor : null,
                    ),
                  ),
                ),
                PopupMenuItem(
                  value: 'progress',
                  child: Text(
                    'Más episodios',
                    style: TextStyle(
                      color:
                          _sortMode == 'progress' ? widget.accentColor : null,
                    ),
                  ),
                ),
                PopupMenuItem(
                  value: 'title',
                  child: Text(
                    'Título A-Z',
                    style: TextStyle(
                      color: _sortMode == 'title' ? widget.accentColor : null,
                    ),
                  ),
                ),
              ],
            ),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            indicatorColor: widget.accentColor,
            labelColor: widget.accentColor,
            unselectedLabelColor: Colors.white60,
            tabs: [
              Tab(text: 'Viendo (${watching.length})'),
              Tab(text: 'Pendiente (${plan.length})'),
              Tab(text: 'Listos (${completed.length})'),
              Tab(text: 'Colecciones (${widget.collections.length})'),
            ],
          ),
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 2),
              child: TextField(
                controller: _searchController,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Filtrar en Mi Lista...',
                  prefixIcon: Icon(Icons.search, color: widget.accentColor),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            setState(() {});
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: kSurfaceColor,
                  contentPadding: const EdgeInsets.symmetric(vertical: 0),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(22),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _buildGrid(watching, 'w'),
                  _buildGrid(plan, 'p'),
                  _buildGrid(completed, 'c'),
                  _buildCollectionsTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RankRingPainter extends CustomPainter {
  final double progress;
  final Color activeColor;

  _RankRingPainter({required this.progress, required this.activeColor});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width / 2) - 9;

    final trackPaint = Paint()
      ..color = const Color(0xFF282C3E)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 11;

    final activePaint = Paint()
      ..color = activeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 11
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress.clamp(0.03, 1.0),
      false,
      activePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _RankRingPainter old) =>
      old.progress != progress || old.activeColor != activeColor;
}

class SettingsPage extends StatelessWidget {
  final List<SavedAnimeEntry> library;
  final int gridColumns;
  final int accentIndex;
  final Color accentColor;
  final String geminiApiKey;
  final Future<void> Function(int index) onAccentChanged;
  final Future<void> Function(int cols) onGridColumnsChanged;
  final Future<void> Function(String key) onGeminiKeyChanged;
  final Future<void> Function() onClearLibrary;
  final String Function() onExportJson;
  final Future<int> Function(String rawJson) onImportJson;

  const SettingsPage({
    super.key,
    required this.library,
    required this.gridColumns,
    required this.accentIndex,
    required this.accentColor,
    required this.geminiApiKey,
    required this.onAccentChanged,
    required this.onGridColumnsChanged,
    required this.onGeminiKeyChanged,
    required this.onClearLibrary,
    required this.onExportJson,
    required this.onImportJson,
  });

  Future<void> _showExportDialog(BuildContext context) async {
    final jsonText = onExportJson();
    await Clipboard.setData(ClipboardData(text: jsonText));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Respaldo JSON copiado al portapapeles.')),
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
                    SnackBar(content: Text('Se restauraron $count animes.')),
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

  Future<void> _showGeminiKeyDialog(BuildContext context) async {
    final ctrl = TextEditingController(text: geminiApiKey);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clave de Gemini API'),
        content: TextField(
          controller: ctrl,
          obscureText: true,
          decoration: const InputDecoration(
            hintText: 'AIza...',
            helperText: 'Se guarda solo en tu teléfono',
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
              await onGeminiKeyChanged(ctrl.text);
              if (ctx.mounted) Navigator.pop(ctx);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Clave de Gemini guardada.')),
                );
              }
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    ctrl.dispose();
  }

  Widget _statDotRow(Color dotColor, String label, int count) {
    return Row(
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(shape: BoxShape.circle, color: dotColor),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
        ),
        Text(
          '$count',
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
        ),
      ],
    );
  }

  Widget _columnCard({
    required int columns,
    required String label,
  }) {
    final selected = gridColumns == columns;
    final barColor = selected ? accentColor : const Color(0xFF3A4158);
    return Expanded(
      child: GestureDetector(
        onTap: () => onGridColumnsChanged(columns),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          height: 118,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: kSurfaceColor,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? accentColor : Colors.white12,
              width: selected ? 1.8 : 1.0,
            ),
          ),
          child: Column(
            children: [
              Expanded(
                child: Row(
                  children: List.generate(
                    columns,
                    (_) => Expanded(
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          color: barColor,
                          borderRadius: BorderRadius.circular(7),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                  color: selected ? Colors.white : Colors.white70,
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
    final watching = library.where((e) => e.listStatus == 'watching').length;
    final plan = library.where((e) => e.listStatus == 'plan').length;
    final completed = library.where((e) => e.listStatus == 'completed').length;
    final totalEps = library.fold<int>(0, (sum, e) => sum + e.watchedEpisodes);
    final rank = RankStatus.compute(totalEps);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Ajustes',
          style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
        children: [
          // Tarjeta principal con anillo de episodios + rango
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: kSurfaceColor,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 124,
                      height: 124,
                      child: CustomPaint(
                        painter: _RankRingPainter(
                          progress: rank.progress,
                          activeColor: accentColor,
                        ),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '$totalEps',
                                style: const TextStyle(
                                  fontSize: 28,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const Text(
                                'episodios',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.white60,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 22),
                    Expanded(
                      child: Column(
                        children: [
                          _statDotRow(
                            const Color(0xFFFF4D6D),
                            'Viendo',
                            watching,
                          ),
                          const SizedBox(height: 16),
                          _statDotRow(
                            const Color(0xFFFFB703),
                            'Pendiente',
                            plan,
                          ),
                          const SizedBox(height: 16),
                          _statDotRow(
                            const Color(0xFF10E88A),
                            'Listos',
                            completed,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: kSurfaceLight,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.workspace_premium_rounded,
                        color: accentColor,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Rango: ${rank.current.name}',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      Text(
                        rank.next != null
                            ? '${rank.remainingToNext} ep para ${rank.next!.name}'
                            : '¡Rango máximo!',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Tema',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          Row(
            children: List.generate(kAccentOptions.length, (i) {
              final opt = kAccentOptions[i];
              final selected = i == accentIndex;
              return Expanded(
                child: GestureDetector(
                  onTap: () => onAccentChanged(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    padding: const EdgeInsets.fromLTRB(8, 10, 8, 12),
                    decoration: BoxDecoration(
                      color: kSurfaceColor,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: selected ? opt.color : Colors.white10,
                        width: selected ? 1.8 : 1.0,
                      ),
                    ),
                    child: Column(
                      children: [
                        Container(
                          height: 8,
                          decoration: BoxDecoration(
                            color: opt.color,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: List.generate(
                            3,
                            (_) => Expanded(
                              child: Container(
                                height: 22,
                                margin:
                                    const EdgeInsets.symmetric(horizontal: 1.5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF2B3146),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Container(
                          width: 18,
                          height: 18,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: opt.color,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          opt.name,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight:
                                selected ? FontWeight.bold : FontWeight.normal,
                            color: selected ? opt.color : Colors.white70,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 20),
          const Text(
            'Vista del catálogo',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _columnCard(columns: 2, label: '2 columnas'),
              const SizedBox(width: 12),
              _columnCard(columns: 3, label: '3 columnas'),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap:
                      library.isEmpty ? null : () => _showExportDialog(context),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: kSurfaceColor,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 19,
                          backgroundColor: accentColor.withAlpha(45),
                          child: Icon(
                            Icons.arrow_upward_rounded,
                            color: accentColor,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Exportar',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                              Text(
                                'Copiar JSON',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.white60,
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
              const SizedBox(width: 12),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => _showImportDialog(context),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: kSurfaceColor,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 19,
                          backgroundColor: accentColor.withAlpha(45),
                          child: Icon(
                            Icons.arrow_downward_rounded,
                            color: accentColor,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Importar',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                              Text(
                                'Desde JSON',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.white60,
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
            ],
          ),
          const SizedBox(height: 14),
          ListTile(
            tileColor: kSurfaceColor,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            leading: Icon(Icons.system_update_rounded, color: accentColor),
            title: const Text('Buscar actualización'),
            subtitle: const Text('Versión actual: v$kAppVersionFallback • GitHub Releases'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => AppUpdateService.checkInteractive(context, accentColor),
          ),
          const SizedBox(height: 10),
          ListTile(
            tileColor: kSurfaceColor,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            leading: Icon(Icons.auto_awesome, color: accentColor),
            title: const Text('Asistente IA (Opcional)'),
            subtitle: Text(
              geminiApiKey.isEmpty
                  ? 'IA pública activa • Clave Gemini opcional'
                  : 'Usando tu clave personal de Gemini',
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _showGeminiKeyDialog(context),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: accentColor.withAlpha(180)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
                foregroundColor: accentColor,
              ),
              onPressed: library.isEmpty
                  ? null
                  : () async {
                      final confirm = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('¿Limpiar Mi Lista?'),
                          content: const Text(
                            'Se borrarán todos los animes guardados, notas, colecciones y progreso.',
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
              child: const Text(
                'Limpiar Mi Lista',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const SizedBox(height: 18),
          const Center(
            child: Text(
              'Grizzly Anime v5.2.5 • Datos de AniList',
              style: TextStyle(color: Colors.white54, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

class _ShimmerPlaceholder extends StatefulWidget {
  const _ShimmerPlaceholder();

  @override
  State<_ShimmerPlaceholder> createState() => _ShimmerPlaceholderState();
}

class _ShimmerPlaceholderState extends State<_ShimmerPlaceholder>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1300),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) {
        final s = _ctrl.value * 2.0 - 0.5;
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(s - 1.0, -0.3),
              end: Alignment(s + 1.0, 0.3),
              colors: const [
                Color(0xFF1A1D2B),
                Color(0xFF282D42),
                Color(0xFF1A1D2B),
              ],
            ),
          ),
        );
      },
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
                          return const _ShimmerPlaceholder();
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
  final List<CustomCollection> collections;
  final SavedAnimeEntry? Function(int id) getEntry;
  final Future<void> Function(SavedAnimeEntry entry) onUpsertEntry;
  final Future<void> Function(int id) onRemoveEntry;
  final Future<void> Function(String colId, int animeId) onToggleCollection;
  final Future<void> Function(String name) onCreateCollection;

  const AnimeDetailPage({
    super.key,
    required this.item,
    required this.heroTag,
    required this.accentColor,
    required this.collections,
    required this.getEntry,
    required this.onUpsertEntry,
    required this.onRemoveEntry,
    required this.onToggleCollection,
    required this.onCreateCollection,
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

  String _studioName = '';
  List<CharacterInfo> _characters = [];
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
          _studioName = result.studioName;
          _characters = result.characters;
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

  Future<void> _openCollectionsPicker() async {
    if (widget.getEntry(widget.item.id) == null) {
      await widget.onUpsertEntry(
        SavedAnimeEntry(
          item: widget.item,
          listStatus: 'plan',
          watchedEpisodes: 0,
        ),
      );
    }
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: kSurfaceColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Añadir a colección',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    if (widget.collections.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          'Primero crea una colección desde Mi Lista → Colecciones.',
                          style: TextStyle(color: Colors.white60),
                        ),
                      )
                    else
                      ...widget.collections.map((col) {
                        final has = col.animeIds.contains(widget.item.id);
                        return CheckboxListTile(
                          value: has,
                          title: Text(col.name),
                          activeColor: widget.accentColor,
                          onChanged: (_) async {
                            await widget.onToggleCollection(
                              col.id,
                              widget.item.id,
                            );
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) setState(() {});
                          },
                        );
                      }),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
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
                          collections: widget.collections,
                          getEntry: widget.getEntry,
                          onUpsertEntry: widget.onUpsertEntry,
                          onRemoveEntry: widget.onRemoveEntry,
                          onToggleCollection: widget.onToggleCollection,
                          onCreateCollection: widget.onCreateCollection,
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
                            if (_studioName.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                'Estudio: $_studioName',
                                style: const TextStyle(color: Colors.white70),
                              ),
                            ],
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
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Guardar en Mi Lista',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _openCollectionsPicker,
                        icon: Icon(
                          Icons.folder_outlined,
                          size: 18,
                          color: widget.accentColor,
                        ),
                        label: Text(
                          'Colección',
                          style: TextStyle(color: widget.accentColor),
                        ),
                      ),
                    ],
                  ),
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
                    if (_characters.isNotEmpty) ...[
                      const SizedBox(height: 22),
                      const Text(
                        'Personajes y voces',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 158,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _characters.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(width: 10),
                          itemBuilder: (_, i) {
                            final c = _characters[i];
                            return SizedBox(
                              width: 96,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: SizedBox(
                                      width: 96,
                                      height: 112,
                                      child: c.imageUrl.isNotEmpty
                                          ? Image.network(
                                              c.imageUrl,
                                              fit: BoxFit.cover,
                                            )
                                          : Container(
                                              color: kSurfaceColor,
                                              child: const Icon(
                                                Icons.person_outline,
                                              ),
                                            ),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    c.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  if (c.voiceActorName.isNotEmpty)
                                    Text(
                                      c.voiceActorName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 10,
                                        color: Colors.white60,
                                      ),
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ],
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