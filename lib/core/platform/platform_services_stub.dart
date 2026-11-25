import 'platform_services.dart';

PlatformServices createPlatformServices() => PlatformServices(
      ocr: const UnavailableOcrEngine('unsupported platform'),
      languageModel: const UnavailableLanguageModel('Unsupported platform'),
      library: MemoryLibraryStorage(),
      platformName: 'Unknown',
      isWeb: false,
    );

Future<void> cleanTemporaryFiles() async {}
