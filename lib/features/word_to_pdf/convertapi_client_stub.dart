import 'convertapi_client.dart';

ConvertApiClient createPlatformConvertApiClient() {
  throw const ConvertApiException(
    'ConvertAPI client tidak tersedia pada platform ini.',
  );
}
