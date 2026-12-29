import 'gotenberg_client.dart';

GotenbergClient createPlatformGotenbergClient() {
  throw const GotenbergException(
    'Gotenberg client tidak tersedia pada platform ini.',
    isConfigurationError: true,
  );
}
