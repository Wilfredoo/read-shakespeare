import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'screens/book_library_screen.dart';
import 'screens/classics_catalog_screen.dart';
import 'providers/ai_config.dart';
import 'providers/book_provider.dart';

void main() {
  runApp(const ReadShakespeareApp());
}

class ReadShakespeareApp extends StatelessWidget {
  const ReadShakespeareApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (context) => BookProvider()),
        ChangeNotifierProvider(create: (context) => AiConfig()),
      ],
      child: MaterialApp(
        title: 'Read Shakespeare',
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: Colors.brown,
            brightness: Brightness.light,
          ),
          useMaterial3: true,
          textTheme: const TextTheme(
            bodyLarge: TextStyle(
              fontSize: 18,
              height: 1.6,
              fontFamily: 'Georgia',
            ),
            bodyMedium: TextStyle(
              fontSize: 16,
              height: 1.5,
              fontFamily: 'Georgia',
            ),
          ),
        ),
        home: const HomeScreen(),
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentTab = 0;

  @override
  Widget build(BuildContext context) {
    final screens = const [BookLibraryScreen(), ClassicsCatalogScreen()];
    return Scaffold(
      body: IndexedStack(index: _currentTab, children: screens),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentTab,
        onDestinationSelected: (index) => setState(() => _currentTab = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.library_books),
            label: 'Library',
          ),
          NavigationDestination(icon: Icon(Icons.menu_book), label: 'Classics'),
        ],
      ),
    );
  }
}
