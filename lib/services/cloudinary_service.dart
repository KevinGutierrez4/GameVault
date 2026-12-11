import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

class CloudinaryService {
  CloudinaryService({http.Client? client}) : _client = client ?? http.Client();

  static const cloudName = String.fromEnvironment('CLOUDINARY_CLOUD_NAME');
  static const uploadPreset = String.fromEnvironment(
    'CLOUDINARY_UPLOAD_PRESET',
  );
  final http.Client _client;

  bool get isConfigured => cloudName.isNotEmpty && uploadPreset.isNotEmpty;

  Future<String> uploadProfileImage({
    required Uint8List bytes,
    required String filename,
    required String mimeType,
  }) async {
    if (!isConfigured) {
      throw StateError(
        'Configura CLOUDINARY_CLOUD_NAME y CLOUDINARY_UPLOAD_PRESET para subir imágenes.',
      );
    }
    if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) {
      throw const FormatException('La imagen debe pesar menos de 5 MB.');
    }
    if (!mimeType.startsWith('image/')) {
      throw const FormatException('Selecciona un archivo de imagen.');
    }

    final request =
        http.MultipartRequest(
            'POST',
            Uri.https('api.cloudinary.com', '/v1_1/$cloudName/image/upload'),
          )
          ..fields['upload_preset'] = uploadPreset
          ..files.add(
            http.MultipartFile.fromBytes(
              'file',
              bytes,
              filename: filename,
              contentType: MediaType.parse(mimeType),
            ),
          );

    final streamed = await _client
        .send(request)
        .timeout(const Duration(seconds: 60));
    final response = await http.Response.fromStream(streamed);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Cloudinary rechazó la imagen (${response.statusCode}).');
    }
    final uri = Uri.tryParse(_readSecureUrl(response.body));
    if (uri == null || uri.scheme != 'https') {
      throw const FormatException('Cloudinary no devolvió una URL segura.');
    }
    return uri.toString();
  }

  String _readSecureUrl(String body) {
    final match = RegExp(r'"secure_url"\s*:\s*"([^"]+)"').firstMatch(body);
    if (match == null)
      throw const FormatException('Respuesta inválida de Cloudinary.');
    return match.group(1)!.replaceAll(r'\/', '/');
  }
}
