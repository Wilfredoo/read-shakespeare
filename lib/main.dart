import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'screens/book_library_screen.dart';
import 'providers/book_provider.dart';

void main() {
  runApp(const ReadShakespeareApp());
}

class ReadShakespeareApp extends StatelessWidget {
  const ReadShakespeareApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => BookProvider(),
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
        home: const BookLibraryScreen(),
      ),
    );
  }
}
