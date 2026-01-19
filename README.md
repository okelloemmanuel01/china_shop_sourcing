# Campus Shoppers Mobile App

A Flutter mobile application for the Campus Shoppers e-commerce platform that shares the same database with the Laravel web application.

## Features

- **User Authentication**: Login and registration
- **Product Catalog**: Browse products with search and category filtering
- **Product Details**: View detailed product information with image gallery
- **Shopping Cart**: Add/remove items, update quantities
- **Checkout**: Place orders through the mobile app
- **Responsive Design**: Optimized for mobile devices

## Setup Instructions

### Prerequisites

1. Flutter SDK (3.10.0 or higher)
2. Dart SDK
3. Android Studio / Xcode for device testing
4. Laravel backend running (campus-shoppers)

### Installation

1. **Navigate to the mobile app directory**
   ```bash
   cd campus_shoppers_mobile
   ```

2. **Install dependencies**
   ```bash
   flutter pub get
   ```

3. **Update API Configuration**
   
   Edit `lib/services/api_service.dart` and update the `baseUrl`:
   ```dart
   static const String baseUrl = 'https://your-domain.com/api';
   ```
   Replace `your-domain.com` with your actual Laravel application domain.

4. **Run the app**
   ```bash
   flutter run
   ```

### Laravel Backend Setup

Make sure your Laravel application has the following API endpoints configured:

- `POST /api/register` - User registration
- `POST /api/login` - User login
- `POST /api/logout` - User logout
- `GET /api/categories` - Get product categories
- `GET /api/products` - Get products with filtering
- `GET /api/products/{id}` - Get product details
- `GET /api/cart` - Get cart items
- `POST /api/cart/add` - Add item to cart
- `PATCH /api/cart/{id}` - Update cart item
- `DELETE /api/cart/{id}` - Remove cart item
- `POST /api/checkout` - Process checkout

### Firebase Setup (Optional - for push notifications)

1. Create a Firebase project
2. Add your Android/iOS app to the project
3. Download and add configuration files:
   - `android/app/google-services.json` (Android)
   - `ios/Runner/GoogleService-Info.plist` (iOS)

## Project Structure

```
lib/
├── models/           # Data models (User, Product, Cart, etc.)
├── services/         # API service for backend communication
├── screens/          # UI screens
│   ├── auth/         # Login and registration screens
│   ├── home/         # Home screen with product grid
│   ├── product/      # Product detail screen
│   └── cart/         # Shopping cart screen
├── utils/            # Utilities and providers
└── main.dart         # App entry point
```

## Key Components

### Models
- **User**: User authentication and profile data
- **Product**: Product information with images, pricing, variants
- **Cart**: Shopping cart items and totals
- **Category**: Product categories

### Services
- **ApiService**: Handles all HTTP requests to Laravel backend
- **AuthProvider**: Manages authentication state

### Screens
- **LoginScreen**: User authentication
- **RegisterScreen**: New user registration
- **HomeScreen**: Product browsing with search and filters
- **ProductDetailScreen**: Detailed product view with add to cart
- **CartScreen**: Shopping cart management and checkout

## API Integration

The mobile app communicates with the Laravel backend through RESTful APIs using Laravel Sanctum for authentication. All API calls are handled through the `ApiService` class.

### Authentication Flow
1. User logs in through mobile app
2. Laravel returns user data and API token
3. Token is stored securely using `flutter_secure_storage`
4. All subsequent API calls include the Bearer token

### Data Synchronization
- Products, categories, and cart data are fetched in real-time from the shared database
- Orders placed through mobile app are immediately available in the Laravel admin panel
- User accounts are shared between web and mobile platforms

## Testing

Run tests using:
```bash
flutter test
```

## Building for Production

### Android
```bash
flutter build apk --release
```

### iOS
```bash
flutter build ios --release
```

## Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Test thoroughly on both platforms
5. Submit a pull request

## License

This project is open-sourced software licensed under the [MIT license](https://opensource.org/licenses/MIT).