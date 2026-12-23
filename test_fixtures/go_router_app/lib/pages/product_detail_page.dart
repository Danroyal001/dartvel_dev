import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class ProductDetailPage extends StatelessWidget {
  final String productId;

  const ProductDetailPage({super.key, required this.productId});

  @override
  Widget build(BuildContext context) {
    final products = {
      '1': {'name': 'Laptop', 'price': 999.99, 'description': 'High-performance laptop for work and gaming', 'image': '💻'},
      '2': {'name': 'Smartphone', 'price': 699.99, 'description': 'Latest smartphone with 5G', 'image': '📱'},
      '3': {'name': 'Headphones', 'price': 199.99, 'description': 'Noise-cancelling wireless headphones', 'image': '🎧'},
      '4': {'name': 'Tablet', 'price': 449.99, 'description': 'Portable tablet for media and productivity', 'image': '📱'},
    };

    final product = products[productId] ?? {'name': 'Unknown', 'price': 0.0, 'description': '', 'image': '❓'};

    return Scaffold(
      appBar: AppBar(
        title: Text(product['name'] as String),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/products'),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(product['image'] as String, style: const TextStyle(fontSize: 64)),
            const SizedBox(height: 16),
            Text(
              product['name'] as String,
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              '\$${product['price']}',
              style: TextStyle(fontSize: 24, color: Theme.of(context).colorScheme.primary),
            ),
            const SizedBox(height: 16),
            Text(
              product['description'] as String,
              style: const TextStyle(fontSize: 16),
            ),
            const Spacer(),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  // In a real app, add to cart
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Added ${product['name']} to cart')),
                  );
                },
                child: const Text('Add to Cart'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}