// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The Apple frameworks that exist to use the network.
const _frameworks = 'Network|CFNetwork|WebKit|SafariServices|CloudKit';

/// The known ways Kotlin, Java, Swift, Objective-C and C code opens a
/// connection, resolves a name or shows a web page. The app has no native
/// networking: its only connection is the dataset download, in Dart
/// (docs/adr/0046-dataset-update-flow.md).
final nativeNetworkUse = RegExp(
  [
    // Both platforms: any class named after a socket, and the C functions.
    r'\b\w*(Socket|SOCKET)(Channel|Factory|Address|Create\w*)?\b',
    r'\b(socket|getaddrinfo|gethostbyname)\s*\(',
    // Java and Android. java.net also has classes that only handle text.
    r'\bjavax?\.net\.(?!(URI|URISyntaxException|URLEncoder|URLDecoder)\b)',
    r'\bandroid\.net\.http\b',
    r'\b(Http|Https|Jar)?URLConnection\b',
    r'\b(openConnection|openStream|toURL)\b',
    r'\bInetAddress\b',
    r'\b(DownloadManager|HttpEngine)\b',
    r'\bandroidx?\.webkit\b',
    r'\b(WebView|CustomTabsIntent)\b',
    r'\b(MediaPlayer|ExoPlayer|VideoView)\b',
    r'\b(CL)?Geocoder\b',
    // Other programs, such as curl, and code loaded from a library file.
    r'\bProcessBuilder\b',
    r'\bgetRuntime\b',
    r'\bSystem\s*\.\s*load(Library)?\b',
    r'\bdlopen\b',
    // Remote push: the app has local notifications only (docs/SPEC.md).
    r'\baps-environment\b',
    r'\bregisterForRemoteNotifications\b',
    r'\bpushToStartToken\w*',
    r'\bpushTokenUpdates\b',
    r'\bpushType\s*:(?!\s*nil\s*[,)])',
    r'\b(PKPushRegistry|WidgetPushHandler|pushHandler)\b',
    r'\bFirebaseMessaging\w*',
    // Libraries, by class, package or Gradle coordinate.
    r'\b[Oo]k[Hh]ttp(\d|Client)?\b',
    r'\b([Rr]etrofit\d?|[Kk]tor|[Vv]olley|[Cc]ronet(Engine)?)\b',
    r'\b([Gg]lide|[Pp]icasso)\b',
    r'\b(Alamofire|AFNetworking|SDWebImage|Kingfisher)\b',
    r'\bAsyncImage\b',
    // Apple platforms.
    r'\b(NS)?(Mutable)?URL(Session|Connection|Request|Download)\w*',
    // The second word is the kind in `import struct Network.NWEndpoint`.
    '\\bimport\\s+(\\w+\\s+)?($_frameworks)\\b',
    '<($_frameworks)/',
    r'\b(sys/socket|netdb|netinet/in|arpa/inet)\.h\b',
    r'\b(NW|nw_)(Connection|Listener|Browser|connection|listener|browser)\w*',
    r'\bCF(Stream|ReadStream|WriteStream|HTTP|FTP|Host|NetService)\w*',
    r'\bgetStreamsTo(Host|HostWithName)\b',
    r'\b(NS)?NetService\w*',
    r'\b(WKWebView|UIWebView|SFSafariViewController)\b',
    r'\b(AVPlayer|AVURLAsset)\w*',
    r'\b(CKContainer|NSUbiquitousKeyValueStore|MCSession)\b',
    // Foundation reads an https URL with these as well as a file.
    // Collections have an append and an insert with the same label.
    r'(?<!\b(append|insert)\s*\(\s*)\bcontentsOf\s*:',
    r'\b\w+WithContentsOfURL\b',
    // The bytes and lines of a URL; `lines()` of a Kotlin text is a call.
    r'\bresourceBytes\b',
    r'\.\s*lines\b(?!\s*\()',
  ].join('|'),
);

/// A comment that is the first thing on its line.
final _leadingComment = RegExp(
  r'^[ \t]*(//[^\r\n]*|/\*[\s\S]*?\*/)',
  multiLine: true,
);

/// What makes the start of a line doubtful in the whole source: a multi-line
/// literal, whose lines can look like comments; a `/*` after other text on its
/// line, which may open a comment that a line starting with `//` closes; and
/// such a line itself, as Kotlin and Swift nest comments.
final _doubtfulComments = RegExp(
  '"""'
  "|'''"
  r'|^[ \t]*[^ \t\r\n][^\r\n]*/\*'
  r'|^[ \t]*//[^\r\n]*\*/',
  multiLine: true,
);

/// The [source] without the comments that start a line.
///
/// Every doubt keeps the text, so that a comment can give a false alarm but
/// does not hide code. A `//` or `/*` after anything else on its line stays:
/// it may be in a literal, such as a URL or a MIME type, and telling literals
/// from code needs a parser for each language. A source with
/// [_doubtfulComments] keeps them all.
String withoutComments(String source) => source.contains(_doubtfulComments)
    ? source
    : source.replaceAll(_leadingComment, ' ');

/// The uses of the network in the native [source], outside the comments that
/// start a line.
List<String> nativeNetworkUses(String source) => [
  for (final match in nativeNetworkUse.allMatches(withoutComments(source)))
    match[0]!,
];

/// The Gradle plugins of Flutter's template.
const _templatePlugins =
    r'com\.android\.application|org\.jetbrains\.kotlin\.android|'
    r'dev\.flutter\.flutter-(gradle-plugin|plugin-loader)';

/// The build of the Flutter SDK, as Flutter's template includes it.
const _flutterTools = r'\("\$flutterSdkPath/packages/flutter_tools/gradle"\)';

/// The Swift package that Flutter generates for the plugins in pubspec.lock.
const _flutterPackage =
    'Flutter/ephemeral/Packages/FlutterGeneratedPluginSwiftPackage';

/// The field of an Xcode project with the path of that package.
const _flutterPath = 'relativePath = $_flutterPackage;';

/// The fields of an Xcode object up to the path of that package.
const _flutterReference = '[^{}]*\\b$_flutterPath';

/// The ways a build in android/ or ios/ adds a library or a build plugin that
/// pubspec.lock, and so `make dependencies`, does not list. The plugins and
/// the package that Flutter's template declares are the only ones allowed.
///
/// In any file but an Xcode project, as Gradle also builds plugins from Kotlin
/// and Java, and Package.swift is Swift.
final nativeDependency = RegExp(
  [
    // Gradle: a `dependencies` handler, `withDependencies` and the like, and a
    // plugin applied from code.
    r'\b(\w*[dD]ependencies|buildscript|pluginManager)\b',
    // Package.swift and Podfile.
    r'\.(package|binaryTarget)\s*\(',
    r"""\bpod\s*\(?\s*["']""",
  ].join('|'),
);

/// The Gradle plugins, which can add libraries too, in a Gradle script.
final gradlePlugin = RegExp(
  [
    // Any id but the literal ones of the template.
    '\\bid\\s*\\(?\\s*(?!["\']($_templatePlugins)["\'])[^\\s=()][^"\'\\s)]*',
    r'\balias\s*(\(|\w+\.plugins\b)',
    r'\bkotlin\s*\(',
    r'\bapply\s*(\(|\{|<|from\b|plugin\b)',
    // Another build, but for the one of the Flutter SDK.
    '\\bincludeBuild\\b(?!$_flutterTools)',
    // Code or libraries in a directory that this test may not read.
    r'\b(projectDir\s*=|setProjectDir\b|srcDirs?\b|setSrcDirs\b)',
    // Another library in place of a reviewed one, or from another server.
    r'\b(resolutionStrategy|useTarget|dependencySubstitution)\b',
    r'\b(maven|ivy)\s*[({]',
    r'\b(mavenLocal|flatDir)\b',
    // The repositories of the template, unless called with nothing: a block, an
    // argument or a call on the result can give them another address.
    r'\b(google|mavenCentral|gradlePluginPortal)\s*\{',
    r'\b(google|mavenCentral|gradlePluginPortal)\s*\(\s*(\)\s*[{.]|[^)\s])',
    // The same, on a repository taken from elsewhere.
    r'\b(MavenArtifactRepository|setUrl|artifactUrls|url)\b',
    // One of them as a value, to change it later: not a statement of its own.
    r'(?<=[^\s{};)]\s*)\b(google|mavenCentral|gradlePluginPortal)\s*\(',
  ].join('|'),
);

/// The system frameworks an Xcode project may link, each exact file name with
/// the reason it is safe. None today: Swift links the system frameworks it
/// imports by itself.
const allowedXcodeLibraries = <String, String>{};

/// The Gradle libraries (`group:name`) and plugins (their id) that were
/// reviewed, each with the reason it is safe. A library that must stay out of
/// the app is a whole declaration, with its configuration and version.
const allowedGradleLibraries = <String, String>{
  'testImplementation("org.testng:testng:7.12.0")':
      'runs the Kotlin unit tests, never in the app',
  'com.android.tools:desugar_jdk_libs':
      'java.time for old Android versions, a part of OpenJDK that '
      'flutter_local_notifications needs (ADR 0055)',
};

/// The Xcode project [code] without the [allowed] system frameworks: their
/// path in the SDK with the name before it, and the comments with their name.
/// The same name in any other folder stays.
String _withoutFrameworks(String code, Iterable<String> allowed) {
  var rest = code;
  for (final name in allowed.map(RegExp.escape)) {
    rest = rest.replaceAll(
      RegExp(
        '(\\bname = $name; )?'
        '\\bpath = System/Library/Frameworks/$name; sourceTree = SDKROOT;'
        '|/\\* $name( in [\\w ]+)? \\*/',
      ),
      ' ',
    );
  }
  return rest;
}

/// The Gradle script [code] without the [allowed] libraries and plugins, each
/// written as one literal, and without the `dependencies` blocks this empties.
/// A block with anything else in it stays.
String _withoutGradleLibraries(String code, Iterable<String> allowed) {
  var rest = code;
  for (final reviewed in allowed) {
    final name = RegExp.escape(reviewed);
    rest = rest.replaceAll(
      RegExp(
        reviewed.contains('(')
            ? '\\b$name'
            : '\\b\\w+\\s*\\(\\s*"$name:[^":\\\$]+"\\s*\\)'
                  '|\\bid\\s*\\(\\s*"$name"\\s*\\)',
      ),
      ' ',
    );
  }
  return rest.replaceAll(RegExp(r'\bdependencies\s*\{\s*\}'), ' ');
}

/// The Swift packages, frameworks and libraries in an Xcode project.
final xcodeLibrary = RegExp(
  [
    r'\bXCRemoteSwiftPackageReference\b',
    // A local package, unless the same braces have Flutter's path.
    '\\{(?!$_flutterReference)[^{}]*\\bXCLocalSwiftPackageReference;',
    // A file name, but not the type of a file (`wrapper.framework`).
    r'(?<!FileType = [^;]*)[^\s/"=;]+\.(xcframework|framework|a|tbd|dylib)\b',
    r'\bOTHER_LDFLAGS\b',
    // With any prefix, such as SYSTEM_.
    r'(FRAMEWORK|LIBRARY)_SEARCH_PATHS\b',
    // A folder that may be outside ios/, which this test does not read: an
    // absolute path, or one with a `..` folder, in quotes or not.
    r'\bpath = "?/',
    r'\bpath = "([^"]*/)?\.\.[/"]',
    r'\bpath = ([^";\n]*/)?\.\.[/;]',
    // The base of every path, and a path from the root of the disk.
    r'\bprojectDirPath = "?[^";\s]',
    r'\bsourceTree = "<absolute>"',
  ].join('|'),
);

/// The libraries that the build file or source at [path] adds, outside the
/// comments that start a line, except the allowed ones.
List<String> nativeDependencies(
  String path,
  String source, {
  Map<String, String> xcode = allowedXcodeLibraries,
  Map<String, String> gradle = allowedGradleLibraries,
}) {
  final patterns = switch (path.split('.').last) {
    'pbxproj' || 'xcconfig' => [xcodeLibrary],
    'kts' || 'gradle' => [nativeDependency, gradlePlugin],
    _ => [nativeDependency],
  };
  final written = withoutComments(source);
  final code = switch (path.split('.').last) {
    'pbxproj' => _withoutFrameworks(written, xcode.keys),
    'kts' || 'gradle' => _withoutGradleLibraries(written, gradle.keys),
    _ => written,
  };
  return [
    for (final pattern in patterns)
      for (final match in pattern.allMatches(code)) match[0]!,
  ];
}

/// Source files, and the files that can add a library to a build.
const _extensions = {
  'pbxproj', 'xcconfig', 'entitlements', 'Podfile', //
  'kt', 'kts', 'java', 'gradle', 'swift', 'h', 'm', 'mm', 'c', 'cc', 'cpp', //
};

/// Directories that tools write and git ignores: builds, plugins and Flutter.
const _generatedDirectories = {
  '.build', '.cxx', '.gradle', '.kotlin', '.symlinks', 'DerivedData', //
  'Flutter.framework', 'App.framework', 'Pods', 'build', 'ephemeral',
};

/// Whether the file or directory at [path] is written by a tool.
bool isGenerated(String path) {
  final name = path.split('/').last;
  return _generatedDirectories.contains(name) ||
      name.startsWith('GeneratedPluginRegistrant.');
}

/// Compiled code, which nobody can review here.
const _binaryExtensions = {
  'a', 'so', 'dylib', 'tbd', 'jar', 'aar', 'framework', 'xcframework', //
};

/// The extension of the file or directory at [path], or its whole name.
String _extension(String path) => path.split(RegExp(r'[./\\]')).last;

/// The files and directories below [directory] that no tool writes.
List<FileSystemEntity> _written(Directory directory) => [
  for (final entry in directory.listSync(followLinks: false))
    if (!isGenerated(entry.path.replaceAll(r'\', '/'))) ...[
      entry,
      if (entry is Directory) ..._written(entry),
    ],
];

/// The hand-written native sources below [directory].
List<File> nativeSources(Directory directory) => [
  for (final entry in _written(directory))
    if (entry is File && _extensions.contains(_extension(entry.path))) entry,
];

/// The compiled libraries below [directory]. The jar of the Gradle wrapper is
/// not in the repository: Flutter writes it.
List<String> nativeBinaries(Directory directory) => [
  for (final entry in _written(directory))
    if (_binaryExtensions.contains(_extension(entry.path)))
      if (entry.path.replaceAll(r'\', '/') case final path
          when !path.endsWith('gradle/wrapper/gradle-wrapper.jar'))
        path,
];

void main() {
  group('the guard', () {
    for (final snippet in [
      // Android.
      'val c = url.openConnection() as HttpURLConnection',
      'val c: HttpsURLConnection = open()',
      'import java.net.URL',
      'import java.net.*',
      'java.net.URL(address).readText()',
      'URL("https://example.org/a").openStream()',
      'import java.net.http.HttpClient',
      'URI(address).toURL().readText()',
      'java.net.URI.create(address).toURL().readBytes()',
      'Socket("example.org", 443)',
      'SSLSocketFactory.getDefault()',
      'DatagramSocket()',
      'ServerSocket(0)',
      'SocketChannel.open()',
      'InetAddress.getByName("example.org")',
      'val client = OkHttpClient()',
      'import okhttp3.Request',
      'implementation("com.squareup.okhttp3:okhttp:5.0.0")',
      'implementation("com.squareup.retrofit2:retrofit:3.0.0")',
      'implementation("io.ktor:ktor-client-core:3.0.0")',
      'Volley.newRequestQueue(context)',
      'CronetEngine.Builder(context)',
      'WebView(context).loadUrl(address)',
      'import android.webkit.WebViewClient',
      'getSystemService(DownloadManager::class.java)',
      'import android.net.http.UrlRequest',
      'HttpEngine.Builder(context).build()',
      'CustomTabsIntent.Builder().build()',
      'MediaPlayer.create(context, uri)',
      'Glide.with(context).load(address)',
      'VideoView(context).setVideoURI(uri)',
      'Geocoder(context)',
      'AsyncImage(model = address, contentDescription = null)',
      'ProcessBuilder("curl", address).start()',
      'Runtime.getRuntime().exec(command)',
      'System.loadLibrary("client")',
      'FirebaseMessaging.getInstance()',
      // iOS.
      'URLSession.shared.dataTask(with: url)',
      'let session: URLSession',
      'URLSessionConfiguration.default',
      'var request = URLRequest(url: url)',
      '[NSURLSession sharedSession]',
      '[NSURLConnection sendSynchronousRequest:request]',
      'NWConnection(host: "example.org", port: 443, using: .tls)',
      'NWListener(using: .tcp)',
      'nw_connection_create(endpoint, parameters)',
      'import Network',
      'import struct Network.NWEndpoint',
      '@import WebKit;',
      '#import <WebKit/WebKit.h>',
      '#import <Network/Network.h>',
      '#include <sys/socket.h>',
      'CLGeocoder().geocodeAddressString(address)',
      'CFStreamCreatePairWithSocketToHost(nil, host, 443, &read, &write)',
      'CFReadStreamOpen(stream)',
      'CFSocketCreate(nil, 0, 0, 0, 0, nil, nil)',
      'CFHTTPMessageCreateRequest(nil, method, url, version)',
      'Stream.getStreamsToHost(withName: host, port: 443)',
      'let view = WKWebView()',
      'SFSafariViewController(url: url)',
      'try Data(contentsOf: url)',
      'try String(contentsOf: url, encoding: .utf8)',
      'NSData(contentsOf: url)',
      'try Data.init(contentsOf: url)',
      'let d: Data = try .init(contentsOf: url)',
      'Data(\n  contentsOf: url\n)',
      'for try await line in url.lines {}',
      'for try await byte in url.resourceBytes {}',
      'NetServiceBrowser()',
      'AVPlayer(url: url)',
      'CKContainer.default()',
      'let host = CFHostCreateWithName(nil, name)',
      '[NSData dataWithContentsOfURL:url]',
      'import Alamofire',
      'getaddrinfo(host, port, &hints, &result)',
      'let fd = socket(AF_INET, SOCK_STREAM, 0)',
      'dlopen(path, RTLD_NOW)',
      '<key>aps-environment</key>',
      'application.registerForRemoteNotifications()',
      'try Activity.request(attributes: a, content: c, pushType: .token)',
      'for await token in activity.pushTokenUpdates {}',
      'Activity<A>.pushToStartTokenUpdates',
      'Activity.request(attributes: a, content: c, pushType: nil ?? .token)',
      'PKPushRegistry(queue: nil)',
      'StaticConfiguration(kind: k) {}.pushHandler(Handler.self)',
      'struct Handler: WidgetPushHandler {}',
      // Code next to comments, and literals that look like comments.
      'let a = "https://example.org"; URLSession.shared.get(a)',
      '/* a */ URLSession.shared /* b */',
      '/*\n// */ URLSession.shared',
      '/* a\n */ URLSession.shared\n/* b */',
      r'val s = "${fetch("https://example.org", OkHttpClient())}"',
      r'let s = "\(load("https://example.org", URLSession.shared))"',
      'val t = "\${type("image/*")}"\nval c = OkHttpClient()\n/* x */',
      "include: ['**/*.jar']\nimplementation 'okhttp3:a'\nexclude '**/*.txt'",
      'let p = #"a"b//c"#; URLSession.shared',
      'val x = 1 /* a\n// */ OkHttpClient()',
      '/*\n/* a */\n// */ OkHttpClient()',
      'val a = """\n// \${OkHttpClient()}\n"""',
      'val a = """\n/*\n"""\nval c = OkHttpClient()\n/* x */',
      "def a = '''\n/*\n'''\ndef c = new OkHttpClient()\n/* x */",
    ]) {
      test(
        'catches ${snippet.replaceAll('\n', ' | ')}',
        () => expect(nativeNetworkUses(snippet), isNotEmpty),
      );
    }

    for (final snippet in [
      '// URLSession in a comment',
      '  // WebView in an indented comment\n  val a = 1',
      '/// Never a `Socket`, see the ADR.',
      '/*\n * HttpURLConnection\n * OkHttp\n */\nval a = 1',
      'var url = URL(fileURLWithPath: path)',
      'var values = URLResourceValues()',
      'let link = "https://github.com/Zadrya"',
      'import android.net.Uri',
      'import java.net.URI',
      'java.net.URLEncoder.encode(text, "UTF-8")',
      'items.append(contentsOf: others)',
      'items.insert(contentsOf: others, at: 0)',
      'for (line in text.lines()) {}',
      'val glideDuration = 3',
      'FileInputStream(file)',
      'FileManager.default.contents(atPath: path)',
      'import androidx.glance.appwidget.GlanceAppWidget',
      'try Activity.request(attributes: a, content: c, pushType: nil)',
      'UNUserNotificationCenter.current().add(request)',
      'struct Widgets: WidgetBundle {}',
      '<key>com.apple.security.application-groups</key>',
      'UIApplication.shared.connectedScenes',
      'repositories { google(); mavenCentral() }',
    ]) {
      test(
        'allows ${snippet.replaceAll('\n', ' | ')}',
        () => expect(nativeNetworkUses(snippet), isEmpty),
      );
    }

    for (final (path, snippets) in [
      (
        'build.gradle.kts',
        [
          'dependencies {\n  implementation("io.sentry:sentry:8.0.0")\n}',
          'project.dependencies.add("implementation", "a:b:1")',
          'buildscript { repositories { google() } }',
          'plugins { id("com.google.gms.google-services") version "4.4.2" }',
          'alias(libs.plugins.sentry)',
          'id(libs.plugins.sentry.get().pluginId)',
          'id(pluginName)',
          'apply<SentryPlugin>()',
          'includeBuild("../sentry")',
          'kotlin("plugin.serialization")',
          'apply(from = "https://example.org/a.gradle.kts")',
          'configurations.all { withDependencies { add(sentry) } }',
          'project(":sentry").projectDir = file("../sentry")',
          'project(":sentry").setProjectDir(file("../sentry"))',
          'sourceSets["main"].jniLibs.srcDir("../../vendor")',
          'sourceSets["main"].jniLibs.setSrcDirs(listOf("../../vendor"))',
          'configurations.all { resolutionStrategy.force("a:b:1") }',
          'eachDependency { useTarget("io.sentry:sentry:8.0.0") }',
          'dependencySubstitution { substitute(module("a:b")) }',
          'repositories { maven { url = uri("https://example.org") } }',
          'repositories { maven("https://example.org") }',
          'repositories { mavenLocal() }',
          'repositories { mavenCentral { url = uri("https://example.org") } }',
          'repositories { mavenCentral() { url = uri("https://example.org") } }',
          'repositories { mavenCentral().setUrl("https://example.org") }',
          'repositories { with(mavenCentral()) { setUrl("https://a.org") } }',
          'repositories { (mavenCentral() as MavenArtifactRepository) }',
          'repositories { with(mavenCentral()) { url = uri("https://a.org") } }',
          'val r = mavenCentral(); r.url = uri("https://a.org")',
          'r.url = uri("https://a.org")',
          'with(mavenCentral()) { change(this) }',
          'val r =\n    mavenCentral()',
          "repositories { mavenCentral artifactUrls: ['https://a.org'] }",
          'repositories { google { url = uri("https://example.org") } }',
          'repositories { gradlePluginPortal { url = uri(address) } }',
          'repositories { ivy { url = uri("https://example.org") } }',
          'repositories { ivy("https://example.org") }',
          'repositories { flatDir { dirs("../vendor") } }',
        ],
      ),
      (
        'build.gradle',
        [
          "dependencies { implementation files('libs/a.jar') }",
          "id 'io.sentry.android.gradle'",
          'alias libs.plugins.sentry',
          "includeBuild '../sentry'",
          "apply plugin: 'io.sentry.android.gradle'",
          "repositories { flatDir dirs: '../vendor' }",
          "repositories { mavenCentral(artifactUrls: ['https://a.org']) }",
          "sourceSets.main.jniLibs.setSrcDirs(['../vendor'])",
        ],
      ),
      (
        'buildSrc/src/main/kotlin/Extra.kt',
        [
          'project.dependencies.add("implementation", "a:b:1")',
          'project.pluginManager.apply("io.sentry.android.gradle")',
        ],
      ),
      (
        'project.pbxproj',
        [
          'isa = XCRemoteSwiftPackageReference;',
          '{ isa = XCLocalSwiftPackageReference; relativePath = ../A; }',
          '{ isa = XCLocalSwiftPackageReference; name = A; relativePath = ../A; }',
          '{ relativePath = ../A; isa = XCLocalSwiftPackageReference; }',
          '{ isa = XCLocalSwiftPackageReference; path = $_flutterPackage; }',
          'path = Vendor/Sentry.xcframework;',
          'path = Vendor/Sentry.framework;',
          'path = System/Library/Frameworks/WebKit.framework;',
          'path = "Vendor/My Sentry.framework";',
          'path = Vendor/libsentry.a;',
          'path = usr/lib/libresolv.tbd;',
          'path = Vendor/libsentry.dylib;',
          'OTHER_LDFLAGS = "-lsentry";',
          r'FRAMEWORK_SEARCH_PATHS = "$(PROJECT_DIR)/../vendor";',
          r'SYSTEM_FRAMEWORK_SEARCH_PATHS = "$(PROJECT_DIR)/../vendor";',
          r'LIBRARY_SEARCH_PATHS = "$(PROJECT_DIR)/../vendor";',
          'isa = PBXFileSystemSynchronizedRootGroup; path = ../vendor;',
          'path = "../my vendor";',
          'path = Runner/../../v;',
          'path = "Runner/../../my v";',
          'path = "a;b/../../v";',
          'path = Runner/..;',
          'path = /opt/v;',
          'path = "/opt/my v";',
          'path = ..;',
          'projectDirPath = ../..;',
          'projectDirPath = "../v";',
          'path = v; sourceTree = "<absolute>";',
          'path = "..";',
        ],
      ),
      ('Debug.xcconfig', [r'OTHER_LDFLAGS = $(inherited) -lsentry']),
      (
        'Package.swift',
        [
          '.package(url: "https://example.org/a", from: "1.0.0")',
          '.binaryTarget(name: "A", url: "https://example.org/a.zip")',
        ],
      ),
      ('Podfile', ["pod 'Sentry'"]),
    ]) {
      for (final snippet in snippets) {
        test(
          'catches the library in $path: ${snippet.replaceAll('\n', ' | ')}',
          () => expect(nativeDependencies(path, snippet), isNotEmpty),
        );
      }
    }

    for (final (path, snippets) in [
      (
        'build.gradle.kts',
        [
          '// dependencies { }',
          'id("com.android.application") version "9.5.3" apply false',
          'id("dev.flutter.flutter-gradle-plugin")',
          'kotlin {\n  compilerOptions {}\n}',
          r'includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")',
          'repositories {\n  google()\n  mavenCentral()\n}',
          'repositories { google(); mavenCentral(); gradlePluginPortal() }',
          'namespace = "com.google.example"',
          'val mavenName = "a"; val ivyName = "b"; val flatDirs = 1',
          'val dependencySubstitutions = 0',
          'val srcDirectory = "a"; fun setSrcDirsLater() {}',
        ],
      ),
      ('MainActivity.kt', ['val intent = Intent().apply { flags = 0 }']),
      (
        'project.pbxproj',
        [
          '{\n isa = XCLocalSwiftPackageReference;\n $_flutterPath\n}',
          '{ isa = XCLocalSwiftPackageReference; name = A; $_flutterPath }',
          '\t\t\tdependencies = (\n\t\t\t);',
          'explicitFileType = wrapper.framework;',
          'lastKnownFileType = "compiled.mach-o.dylib";',
          'name = Frameworks;',
          'path = main.app;',
          'path = Flutter/Debug.xcconfig;',
          'path = "Runner-Bridging-Header.h";',
          'path = Runner/a..b.swift;',
          'projectDirPath = "";',
          'path = Shared/Curve.swift; sourceTree = SOURCE_ROOT;',
          'path = Runner; sourceTree = "<group>"; name = "/../";',
          'LD_RUNPATH_SEARCH_PATHS = "@executable_path/../Frameworks";',
        ],
      ),
    ]) {
      for (final snippet in snippets) {
        test(
          'allows in $path: ${snippet.replaceAll('\n', ' | ')}',
          () => expect(nativeDependencies(path, snippet), isEmpty),
        );
      }
    }

    test('allows a system framework only by its exact name and place', () {
      List<String> found(String source) => nativeDependencies(
        'project.pbxproj',
        source,
        xcode: {'WidgetKit.framework': 'draws the widget'},
      );
      const system = 'path = System/Library/Frameworks';
      const sdk = 'sourceTree = SDKROOT;';
      for (final source in [
        'name = WidgetKit.framework; $system/WidgetKit.framework; $sdk',
        'A1 /* WidgetKit.framework */,',
        'A2 /* WidgetKit.framework in Frameworks */ = {isa = PBXBuildFile; };',
      ]) {
        expect(found(source), isEmpty, reason: source);
      }
      for (final source in [
        '$system/MyWidgetKit.framework; $sdk',
        '$system/WidgetKit.xcframework; $sdk',
        '$system/WidgetKit.framework; sourceTree = "<group>";',
        'path = WidgetKit.framework; sourceTree = "<group>";',
        'path = Vendor/WidgetKit.framework; sourceTree = "<group>";',
        'path = "Vendor/My WidgetKit.framework"; sourceTree = "<group>";',
        'name = "My WidgetKit.framework";',
        'name = WidgetKit.framework; path = Vendor/WidgetKit;',
        'A1 /* My WidgetKit.framework */,',
      ]) {
        expect(found(source), isNotEmpty, reason: source);
      }
    });

    test('allows a Gradle library or plugin only by its exact name', () {
      List<String> found(String source) => nativeDependencies(
        'build.gradle.kts',
        source,
        gradle: {
          'androidx.glance:glance-appwidget': 'draws the widget',
          'org.jetbrains.kotlin.plugin.compose': 'compiles the widget',
          'testImplementation("org.testng:testng:7.12.0")': 'runs the tests',
        },
      );
      const glance = 'implementation("androidx.glance:glance-appwidget:1.2.0")';
      for (final source in [
        'dependencies {\n  $glance\n}',
        'plugins { id("org.jetbrains.kotlin.plugin.compose") version "2.4.0" }',
        'dependencies {\n  testImplementation("org.testng:testng:7.12.0")\n}',
      ]) {
        expect(found(source), isEmpty, reason: source);
      }
      for (final source in [
        'dependencies {\n  $glance\n  implementation("a:b:1")\n}',
        'dependencies {\n  $glance\n  implementation(libs.b)\n}',
        'dependencies {\n  $glance { because("x") }\n}',
        'dependencies { implementation("androidx.glance:glance-wear:1") }',
        'dependencies { api("x.androidx.glance:glance-appwidget:1") }',
        r'dependencies { api("androidx.glance:glance-appwidget:$v") }',
        'dependencies { implementation(files("libs/glance.jar")) }',
        'plugins { id("org.jetbrains.kotlin.plugin.compose.x") }',
        // A whole declaration allows no other configuration or version.
        'dependencies { implementation("org.testng:testng:7.12.0") }',
        'dependencies { xtestImplementation("org.testng:testng:7.12.0") }',
        'dependencies { testImplementation("org.testng:testng:7.13.0") }',
        'dependencies { testImplementation("org.testng:testng:+") }',
      ]) {
        expect(found(source), isNotEmpty, reason: source);
      }
    });

    test('reads no generated file', () {
      final root = Directory.systemTemp.createTempSync('native_network');
      addTearDown(() => root.deleteSync(recursive: true));
      for (final path in [
        'Runner/Written.swift',
        'Runner/Written.entitlements',
        'Flutter/Written.xcconfig',
        'Runner/GeneratedPluginRegistrant.m',
        'app/src/main/java/plugins/GeneratedPluginRegistrant.java',
        'Pods/Library/Client.swift',
        '.symlinks/plugins/a/A.swift',
        'Flutter/ephemeral/Packages/A.swift',
        'app/build/generated/A.kt',
        'Pods/Pods.xcodeproj/project.pbxproj',
        'Runner/notes.txt',
      ]) {
        File('${root.path}/$path')
          ..createSync(recursive: true)
          ..writeAsStringSync('URLSession');
      }
      expect(
        [
          for (final file in nativeSources(root))
            file.path.replaceAll(r'\', '/').split('/').last,
        ],
        unorderedEquals([
          'Written.swift',
          'Written.entitlements',
          'Written.xcconfig',
        ]),
      );
    });
  });

  test('the guard finds the compiled libraries, but for generated ones', () {
    final root = Directory.systemTemp.createTempSync('native_binaries');
    addTearDown(() => root.deleteSync(recursive: true));
    for (final path in [
      'app/src/main/jniLibs/arm64-v8a/libsentry.so',
      'app/libs/sentry.aar',
      'app/libs/sentry.jar',
      'Runner/Sentry.framework/Info.plist',
      'Runner/libsentry.dylib',
      'Runner/libsentry.tbd',
      'Runner/Sentry.xcframework/Info.plist',
      'Runner/libsentry.a',
      'Runner/notes.txt',
      'gradle/wrapper/gradle-wrapper.jar',
      'app/build/libs/app.jar',
      'Flutter/ephemeral/A.framework/A',
    ]) {
      File('${root.path}/$path').createSync(recursive: true);
    }
    expect(
      {for (final path in nativeBinaries(root)) path.split('/').last},
      {
        'libsentry.so', 'sentry.aar', 'sentry.jar', 'Sentry.framework', //
        'Sentry.xcframework', 'libsentry.a', 'libsentry.dylib', //
        'libsentry.tbd',
      },
    );
  });

  final sources = {
    for (final directory in [Directory('android'), Directory('ios')])
      for (final file in nativeSources(directory))
        file.path.replaceAll(r'\', '/'): file.readAsStringSync(),
  };

  /// The matches of [search] in each source that has any.
  Map<String, List<String>> offenders(
    List<String> Function(String path, String source) search,
  ) => {
    for (final MapEntry(key: path, value: source) in sources.entries)
      if (search(path, source) case final found when found.isNotEmpty)
        path: found,
  };

  test('no native source of the app names the network', () {
    // The search does find the app's sources, in each language.
    expect(
      sources.keys,
      containsAll([
        'android/app/build.gradle.kts',
        'android/app/src/main/kotlin/io/github/zadrya/app/MainActivity.kt',
        'ios/Runner/AppDelegate.swift',
        'ios/Runner/Runner-Bridging-Header.h',
        'ios/Runner.xcodeproj/project.pbxproj',
        'ios/Flutter/Debug.xcconfig',
      ]),
    );
    expect(offenders((_, source) => nativeNetworkUses(source)), isEmpty);
  });

  test('android/ and ios/ hold no compiled library', () {
    expect([
      for (final name in ['android', 'ios']) ...nativeBinaries(Directory(name)),
    ], isEmpty);
  });

  test('the native builds add no library of their own', () {
    expect(
      offenders(nativeDependencies),
      isEmpty,
      reason:
          'make dependencies does not see it: review its network use, then add '
          'its exact name, with the reason, to allowedGradleLibraries or '
          'allowedXcodeLibraries. For a path in the Xcode project, keep the '
          'folder in ios/ and write its path from there, without ".."',
    );
  });
}
