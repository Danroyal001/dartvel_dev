import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

final apiResultProvider = StateProvider<String>((ref) => 'Press button to fetch data');
final isLoadingProvider = StateProvider<bool>((ref) => false);

class ApiPage extends ConsumerWidget {
  const ApiPage({super.key});

  Future<void> _fetchData(WidgetRef ref) async {
    ref.read(isLoadingProvider.notifier).state = true;
    ref.read(apiResultProvider.notifier).state = 'Loading...';

    try {
      final response = await http.get(
        Uri.parse('https://jsonplaceholder.typicode.com/posts/1'),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        ref.read(apiResultProvider.notifier).state = 'Title: ${data['title']}\n\nBody: ${data['body']}';
      } else {
        ref.read(apiResultProvider.notifier).state = 'Error: ${response.statusCode}';
      }
    } catch (e) {
      ref.read(apiResultProvider.notifier).state = 'Error: $e';
    } finally {
      ref.read(isLoadingProvider.notifier).state = false;
    }
  }

  Future<void> _postData(WidgetRef ref) async {
    ref.read(isLoadingProvider.notifier).state = true;
    ref.read(apiResultProvider.notifier).state = 'Posting data...';

    try {
      final response = await http.post(
        Uri.parse('https://jsonplaceholder.typicode.com/posts'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'title': 'Test Post',
          'body': 'This is a test post from Flutter with Riverpod',
          'userId': 1,
        }),
      );

      if (response.statusCode == 201) {
        final data = json.decode(response.body);
        ref.read(apiResultProvider.notifier).state = 'Created post with ID: ${data['id']}';
      } else {
        ref.read(apiResultProvider.notifier).state = 'Error: ${response.statusCode}';
      }
    } catch (e) {
      ref.read(apiResultProvider.notifier).state = 'Error: $e';
    } finally {
      ref.read(isLoadingProvider.notifier).state = false;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final result = ref.watch(apiResultProvider);
    final isLoading = ref.watch(isLoadingProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('API Demo'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/'),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('HTTP Calls Demo', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: isLoading ? null : () => _fetchData(ref),
              child: isLoading ? const CircularProgressIndicator() : const Text('GET /posts/1'),
            ),
            const SizedBox(height: 10),
            ElevatedButton(
              onPressed: isLoading ? null : () => _postData(ref),
              child: isLoading ? const CircularProgressIndicator() : const Text('POST /posts'),
            ),
            const SizedBox(height: 20),
            const Text('Result:', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            Expanded(
              child: SingleChildScrollView(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.grey[100],
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.grey[300]!),
                  ),
                  child: Text(
                    result,
                    style: const TextStyle(fontFamily: 'monospace'),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}