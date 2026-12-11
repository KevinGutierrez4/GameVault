import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/game.dart';
import '../models/gaming_content.dart';

class GamingDataService {
  GamingDataService({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;
  static const _configuredBase = String.fromEnvironment('GAMEVAULT_API_URL');
  static String get baseUrl => _configuredBase.isNotEmpty
      ? _configuredBase
      : kIsWeb
      ? 'http://localhost:8787/api'
      : 'http://10.0.2.2:8787/api';
  Uri _uri(String path, [Map<String, String>? query]) =>
      Uri.parse('$baseUrl$path').replace(queryParameters: query);

  Future<Map<String, dynamic>> _get(
    String path, [
    Map<String, String>? query,
  ]) async {
    final response = await _client
        .get(_uri(path, query), headers: const {'Accept': 'application/json'})
        .timeout(const Duration(seconds: 120));
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    if (response.statusCode != 200)
      throw Exception(
        body is Map
            ? body['error'] ?? 'No se pudo cargar la información'
            : 'No se pudo cargar la información',
      );
    return body as Map<String, dynamic>;
  }

  Future<GamingPage> getGames({String query = '', int page = 1}) async =>
      GamingPage.fromJson(await _get('/games', {'q': query, 'page': '$page'}));
  Future<GamingPage> getUpcoming({
    String query = '',
    int page = 1,
    DateTime? date,
    bool all = false,
  }) async {
    Map<String, String> parameters(int requestedPage) => {
      'q': query,
      'page': '$requestedPage',
      if (all) 'all': '1',
      if (date != null)
        'date':
            '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
    };

    final first = GamingPage.fromJson(
      await _get('/upcoming', parameters(page)),
    );
    if (!all || first.games.length >= first.total) return first;

    // También permite completar la cartelera si un servidor API antiguo aún
    // entrega 24 resultados por página aunque reciba all=1.
    final pages = <GamingGame>[...first.games];
    const pageSizeFallback = 24;
    final lastPage = (first.total / pageSizeFallback).ceil();
    for (var start = page + 1; start <= lastPage; start += 3) {
      final end = (start + 3 <= lastPage + 1) ? start + 3 : lastPage + 1;
      final batch = await Future.wait(
        [for (var next = start; next < end; next++) next].map(
          (next) async =>
              GamingPage.fromJson(await _get('/upcoming', parameters(next))),
        ),
      );
      for (final result in batch) {
        pages.addAll(result.games);
      }
    }
    return GamingPage(
      games: pages.take(first.total).toList(),
      total: first.total,
      page: first.page,
      updatedAt: first.updatedAt,
      source: first.source,
    );
  }

  Future<VideoGameDetails> getDetails(String slug) async =>
      VideoGameDetails.fromJson(
        await _get('/games/${Uri.encodeComponent(slug)}'),
      );
  Future<List<GamingNews>> getNews() async =>
      ((await _get('/news'))['items'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => GamingNews.fromJson(Map<String, dynamic>.from(e)))
          .toList();

  Future<GamingNewsArticle> getNewsArticle(GamingNews item) async {
    try {
      final response = await _client
          .post(
            _uri('/news/article'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({'id': item.id}),
          )
          .timeout(const Duration(seconds: 180));
      final body = jsonDecode(utf8.decode(response.bodyBytes));
      if (response.statusCode != 200) {
        throw Exception(
          body is Map
              ? body['error'] ?? 'No se pudo preparar el resumen de la noticia'
              : 'No se pudo preparar el resumen de la noticia',
        );
      }
      return GamingNewsArticle.fromJson(Map<String, dynamic>.from(body));
    } catch (_) {
      // El resumen del feed mantiene la lectura si la API deja de responder.
      if (item.summary.trim().isNotEmpty) {
        return GamingNewsArticle.fromFeed(item);
      }
      rethrow;
    }
  }

  Future<String> askAssistant(
    String question,
    List<GamingChatLine> history,
    List<Game> games,
    List<GamingNews> news,
  ) async {
    final response = await _client
        .post(
          _uri('/assistant'),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({
            'question': question,
            'history': history.map((e) => e.toJson()).toList(),
            'games': games.take(24).map((e) => e.toAssistantContext()).toList(),
            'news': news.take(10).map((e) => e.toJson()).toList(),
          }),
        )
        .timeout(const Duration(seconds: 180));
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    if (response.statusCode != 200)
      throw Exception(
        body is Map
            ? body['error'] ?? 'No se pudo consultar la IA'
            : 'No se pudo consultar la IA',
      );
    return body['answer'] as String? ?? 'No llegó una respuesta.';
  }

  void dispose() => _client.close();
}

class GamingChatLine {
  const GamingChatLine(this.role, this.text);
  final String role, text;
  Map<String, String> toJson() => {'role': role, 'text': text};
}
