import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class ProductListPage extends StatelessWidget {
  const ProductListPage({super.key});

  @override
  Widget build(BuildContext context) {
    final products = [
      {'id': '1', 'name': 'Laptop', 'price': 999.99, 'image': '💻'},
      {'id': '2', 'name': 'Smartphone', 'price': 699.99, 'image': '📱'},
      {'id': '3', 'name': 'Headphones', 'price': 199.99, 'image': '🎧'},
      {'id': '4', 'name': 'Tablet', 'price': 449.99, 'image': '📱'},
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Products'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/'),
        ),
      ),
      body: ListView.builder(
        itemCount: products.length,
        itemBuilder: (context, index) {
          final product = products[index];
          return ListTile(
            leading: Text(product['image'] as String, style: const TextStyle(fontSize: 32)),
            title: Text(product['name'] as String),
            subtitle: Text('\$${product['price']}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.go('/products/${product['id']}'),
          );
        },
      ),
    );
  }
}