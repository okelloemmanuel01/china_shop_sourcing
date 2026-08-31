import 'dart:async';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

/// Hash a password using SHA-256 with the email as salt.
String _hashPassword(String password, String email) {
  final salted = '$email:$password';
  return sha256.convert(utf8.encode(salted)).toString();
}

class DatabaseService {
  static final DatabaseService instance = DatabaseService._init();
  static Database? _database;

  DatabaseService._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('pikup.db');
    await _ensureSchemaPatches(_database!);
    return _database!;
  }

  Future<void> _ensureSchemaPatches(Database db) async {
    try {
      final cols = await db.rawQuery('PRAGMA table_info(products)');
      final names = cols.map((c) => c['name']?.toString()).whereType<String>().toSet();
      if (!names.contains('is_flash_sale')) {
        await db.execute(
          'ALTER TABLE products ADD COLUMN is_flash_sale INTEGER NOT NULL DEFAULT 0',
        );
        await db.execute('''
          UPDATE products
          SET is_flash_sale = 1
          WHERE discount_price IS NOT NULL AND discount_price < price
        ''');
      }
      if (!names.contains('order_unit')) {
        await db.execute('ALTER TABLE products ADD COLUMN order_unit TEXT');
      }
      if (!names.contains('order_quantity')) {
        await db.execute('ALTER TABLE products ADD COLUMN order_quantity INTEGER');
      }
    } catch (e) {
      debugPrint('Schema patch error: $e');
    }
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 15,
      onCreate: _createDB,
      onUpgrade: _upgradeDB,
    );
  }

  Future _upgradeDB(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      // Add location fields to shops
      await db.execute('ALTER TABLE shops ADD COLUMN latitude REAL');
      await db.execute('ALTER TABLE shops ADD COLUMN longitude REAL');
      await db.execute('ALTER TABLE shops ADD COLUMN city TEXT');
      await db.execute('ALTER TABLE shops ADD COLUMN address TEXT');
      
      // Add location fields to orders
      await db.execute('ALTER TABLE orders ADD COLUMN delivery_latitude REAL');
      await db.execute('ALTER TABLE orders ADD COLUMN delivery_longitude REAL');
      await db.execute('ALTER TABLE orders ADD COLUMN transport_fee REAL DEFAULT 2000');
      await db.execute('ALTER TABLE orders ADD COLUMN admin_commission REAL DEFAULT 0');
      await db.execute('ALTER TABLE orders ADD COLUMN seller_amount REAL DEFAULT 0');
      
      // Create wallets table
      await db.execute('''
        CREATE TABLE IF NOT EXISTS wallets (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          user_id INTEGER NOT NULL UNIQUE,
          balance REAL DEFAULT 0,
          total_earned REAL DEFAULT 0,
          total_withdrawn REAL DEFAULT 0,
          updated_at TEXT NOT NULL,
          FOREIGN KEY (user_id) REFERENCES users (id)
        )
      ''');
      
      // Create transactions table
      await db.execute('''
        CREATE TABLE IF NOT EXISTS transactions (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          user_id INTEGER NOT NULL,
          order_id INTEGER,
          type TEXT NOT NULL,
          amount REAL NOT NULL,
          fee REAL DEFAULT 0,
          status TEXT DEFAULT 'pending',
          reference TEXT,
          description TEXT,
          created_at TEXT NOT NULL,
          FOREIGN KEY (user_id) REFERENCES users (id),
          FOREIGN KEY (order_id) REFERENCES orders (id)
        )
      ''');
      
      // Create withdrawals table
      await db.execute('''
        CREATE TABLE IF NOT EXISTS withdrawals (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          user_id INTEGER NOT NULL,
          amount REAL NOT NULL,
          fee REAL NOT NULL,
          net_amount REAL NOT NULL,
          phone TEXT NOT NULL,
          status TEXT DEFAULT 'pending',
          reference TEXT,
          iotec_response TEXT,
          created_at TEXT NOT NULL,
          processed_at TEXT,
          FOREIGN KEY (user_id) REFERENCES users (id)
        )
      ''');
    }
    
    if (oldVersion < 3) {
      // Add phone and email columns to shops table
      await db.execute('ALTER TABLE shops ADD COLUMN phone TEXT');
      await db.execute('ALTER TABLE shops ADD COLUMN email TEXT');
    }

    if (oldVersion < 4) {
      // Create rides table
      await db.execute('''
        CREATE TABLE IF NOT EXISTS rides (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          client_id INTEGER NOT NULL,
          driver_id INTEGER,
          pickup_address TEXT NOT NULL,
          pickup_lat REAL NOT NULL,
          pickup_lng REAL NOT NULL,
          destination_address TEXT NOT NULL,
          destination_lat REAL NOT NULL,
          destination_lng REAL NOT NULL,
          distance_km REAL NOT NULL,
          fare REAL NOT NULL,
          status TEXT DEFAULT 'pending',
          payment_method TEXT DEFAULT 'cash',
          payment_status TEXT DEFAULT 'pending',
          driver_lat REAL,
          driver_lng REAL,
          client_phone TEXT,
          driver_phone TEXT,
          client_name TEXT,
          driver_name TEXT,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          FOREIGN KEY (client_id) REFERENCES users (id),
          FOREIGN KEY (driver_id) REFERENCES users (id)
        )
      ''');
    }

    if (oldVersion < 5) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS app_settings (
          key TEXT PRIMARY KEY,
          value TEXT NOT NULL,
          updated_at TEXT NOT NULL
        )
      ''');
      // Insert defaults
      final now = DateTime.now().toIso8601String();
      await db.insert('app_settings', {'key': 'ride_rate_per_km', 'value': '500', 'updated_at': now});
      await db.insert('app_settings', {'key': 'ride_base_fare', 'value': '2000', 'updated_at': now});
      await db.insert('app_settings', {'key': 'product_commission_pct', 'value': '10', 'updated_at': now});
      await db.insert('app_settings', {'key': 'withdrawal_fee', 'value': '500', 'updated_at': now});
    }

    if (oldVersion < 7) {
      await db.execute('ALTER TABLE cart ADD COLUMN product_name TEXT');
      await db.execute('ALTER TABLE cart ADD COLUMN price REAL');
      await db.execute('ALTER TABLE cart ADD COLUMN image TEXT');
    }

    if (oldVersion < 6) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS coverage_regions (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL,
          center_latitude REAL NOT NULL,
          center_longitude REAL NOT NULL,
          radius_km REAL NOT NULL DEFAULT 5,
          is_active INTEGER DEFAULT 1,
          created_at TEXT NOT NULL
        )
      ''');
    }

    if (oldVersion < 8) {
      await db.execute('ALTER TABLE orders ADD COLUMN delivery_notes TEXT');
      await db.execute('ALTER TABLE orders ADD COLUMN delivery_guy_latitude REAL');
      await db.execute('ALTER TABLE orders ADD COLUMN delivery_guy_longitude REAL');
    }

    if (oldVersion < 9) {
      await db.execute('ALTER TABLE products ADD COLUMN sync_id TEXT');
    }

    if (oldVersion < 10) {
      final existing = await db.query(
        'categories',
        where: 'name = ?',
        whereArgs: ['Wines & Spirits'],
        limit: 1,
      );
      if (existing.isEmpty) {
        await db.insert('categories', {
          'name': 'Wines & Spirits',
          'created_at': DateTime.now().toIso8601String(),
        });
      }
    }

    if (oldVersion < 11) {
      await db.execute('ALTER TABLE cart ADD COLUMN shop_id INTEGER');
      await db.execute('ALTER TABLE cart ADD COLUMN shop_name TEXT');
      // Backfill shop fields from products for existing cart rows.
      await db.execute('''
        UPDATE cart
        SET shop_id = (
          SELECT p.shop_id FROM products p WHERE p.id = cart.product_id
        ),
        shop_name = (
          SELECT s.name FROM products p
          LEFT JOIN shops s ON p.shop_id = s.id
          WHERE p.id = cart.product_id
        )
        WHERE shop_id IS NULL
      ''');
    }

    if (oldVersion < 12) {
      await db.execute(
        'ALTER TABLE shops ADD COLUMN is_active INTEGER NOT NULL DEFAULT 1',
      );
    }

    if (oldVersion < 13) {
      await db.execute('ALTER TABLE users ADD COLUMN referral_code TEXT');
      await db.execute('ALTER TABLE users ADD COLUMN referred_by INTEGER');
      await db.execute(
        'CREATE UNIQUE INDEX IF NOT EXISTS idx_users_referral_code '
        'ON users(referral_code)',
      );
    }

    if (oldVersion < 14) {
      await db.execute(
        'ALTER TABLE products ADD COLUMN is_flash_sale INTEGER NOT NULL DEFAULT 0',
      );
      await db.execute('''
        UPDATE products
        SET is_flash_sale = 1
        WHERE discount_price IS NOT NULL AND discount_price < price
      ''');
    }

    if (oldVersion < 15) {
      await db.execute('ALTER TABLE products ADD COLUMN order_unit TEXT');
      await db.execute('ALTER TABLE products ADD COLUMN order_quantity INTEGER');
    }
  }

  Future _createDB(Database db, int version) async {
    // Users table
    await db.execute('''
      CREATE TABLE users (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        email TEXT UNIQUE NOT NULL,
        password TEXT NOT NULL,
        phone TEXT,
        role TEXT NOT NULL DEFAULT 'user',
        referral_code TEXT UNIQUE,
        referred_by INTEGER,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    // Categories table
    await db.execute('''
      CREATE TABLE categories (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        image TEXT,
        created_at TEXT NOT NULL
      )
    ''');

    // Shops table
    await db.execute('''
      CREATE TABLE shops (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        seller_id INTEGER NOT NULL,
        name TEXT NOT NULL,
        logo TEXT,
        description TEXT,
        phone TEXT,
        email TEXT,
        latitude REAL,
        longitude REAL,
        city TEXT,
        address TEXT,
        is_active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL,
        FOREIGN KEY (seller_id) REFERENCES users (id)
      )
    ''');

    // Products table
    await db.execute('''
      CREATE TABLE products (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sync_id TEXT,
        shop_id INTEGER NOT NULL,
        category_id INTEGER NOT NULL,
        name TEXT NOT NULL,
        description TEXT,
        price REAL NOT NULL,
        discount_price REAL,
        image TEXT,
        stock_quantity INTEGER DEFAULT 0,
        is_promoted INTEGER DEFAULT 0,
        is_flash_sale INTEGER NOT NULL DEFAULT 0,
        order_unit TEXT,
        order_quantity INTEGER,
        created_at TEXT NOT NULL,
        FOREIGN KEY (shop_id) REFERENCES shops (id),
        FOREIGN KEY (category_id) REFERENCES categories (id)
      )
    ''');

    // Cart table
    await db.execute('''
      CREATE TABLE cart (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        product_id INTEGER NOT NULL,
        product_name TEXT,
        price REAL,
        image TEXT,
        shop_id INTEGER,
        shop_name TEXT,
        quantity INTEGER NOT NULL,
        created_at TEXT NOT NULL,
        FOREIGN KEY (user_id) REFERENCES users (id),
        FOREIGN KEY (product_id) REFERENCES products (id)
      )
    ''');

    // Orders table
    await db.execute('''
      CREATE TABLE orders (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        total_amount REAL NOT NULL,
        delivery_address TEXT NOT NULL,
        delivery_area TEXT NOT NULL,
        delivery_latitude REAL,
        delivery_longitude REAL,
        delivery_notes TEXT,
        delivery_guy_latitude REAL,
        delivery_guy_longitude REAL,
        phone TEXT NOT NULL,
        payment_method TEXT NOT NULL,
        payment_status TEXT DEFAULT 'pending',
        order_status TEXT DEFAULT 'pending',
        delivery_guy_id INTEGER,
        transport_fee REAL DEFAULT 2000,
        admin_commission REAL DEFAULT 0,
        seller_amount REAL DEFAULT 0,
        created_at TEXT NOT NULL,
        FOREIGN KEY (user_id) REFERENCES users (id),
        FOREIGN KEY (delivery_guy_id) REFERENCES users (id)
      )
    ''');

    // Order items table
    await db.execute('''
      CREATE TABLE order_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        order_id INTEGER NOT NULL,
        product_id INTEGER NOT NULL,
        shop_id INTEGER NOT NULL,
        quantity INTEGER NOT NULL,
        price REAL NOT NULL,
        FOREIGN KEY (order_id) REFERENCES orders (id),
        FOREIGN KEY (product_id) REFERENCES products (id),
        FOREIGN KEY (shop_id) REFERENCES shops (id)
      )
    ''');

    // Sales table for seller analytics
    await db.execute('''
      CREATE TABLE sales (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        seller_id INTEGER NOT NULL,
        order_id INTEGER NOT NULL,
        product_id INTEGER NOT NULL,
        quantity INTEGER NOT NULL,
        amount REAL NOT NULL,
        commission REAL DEFAULT 0,
        status TEXT DEFAULT 'pending',
        created_at TEXT NOT NULL,
        FOREIGN KEY (seller_id) REFERENCES users (id),
        FOREIGN KEY (order_id) REFERENCES orders (id),
        FOREIGN KEY (product_id) REFERENCES products (id)
      )
    ''');

    // Delivery requests table
    await db.execute('''
      CREATE TABLE delivery_requests (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        order_id INTEGER NOT NULL,
        delivery_guy_id INTEGER,
        shop_id INTEGER NOT NULL,
        status TEXT DEFAULT 'pending',
        accepted_at TEXT,
        delivered_at TEXT,
        created_at TEXT NOT NULL,
        FOREIGN KEY (order_id) REFERENCES orders (id),
        FOREIGN KEY (delivery_guy_id) REFERENCES users (id),
        FOREIGN KEY (shop_id) REFERENCES shops (id)
      )
    ''');
    
    // Wallets table
    await db.execute('''
      CREATE TABLE wallets (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL UNIQUE,
        balance REAL DEFAULT 0,
        total_earned REAL DEFAULT 0,
        total_withdrawn REAL DEFAULT 0,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (user_id) REFERENCES users (id)
      )
    ''');
    
    // Transactions table
    await db.execute('''
      CREATE TABLE transactions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        order_id INTEGER,
        type TEXT NOT NULL,
        amount REAL NOT NULL,
        fee REAL DEFAULT 0,
        status TEXT DEFAULT 'pending',
        reference TEXT,
        description TEXT,
        created_at TEXT NOT NULL,
        FOREIGN KEY (user_id) REFERENCES users (id),
        FOREIGN KEY (order_id) REFERENCES orders (id)
      )
    ''');
    
    // Withdrawals table
    await db.execute('''
      CREATE TABLE withdrawals (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        amount REAL NOT NULL,
        fee REAL NOT NULL,
        net_amount REAL NOT NULL,
        phone TEXT NOT NULL,
        status TEXT DEFAULT 'pending',
        reference TEXT,
        iotec_response TEXT,
        created_at TEXT NOT NULL,
        processed_at TEXT,
        FOREIGN KEY (user_id) REFERENCES users (id)
      )
    ''');

    // Rides table
    await db.execute('''
      CREATE TABLE rides (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        client_id INTEGER NOT NULL,
        driver_id INTEGER,
        pickup_address TEXT NOT NULL,
        pickup_lat REAL NOT NULL,
        pickup_lng REAL NOT NULL,
        destination_address TEXT NOT NULL,
        destination_lat REAL NOT NULL,
        destination_lng REAL NOT NULL,
        distance_km REAL NOT NULL,
        fare REAL NOT NULL,
        status TEXT DEFAULT 'pending',
        payment_method TEXT DEFAULT 'cash',
        payment_status TEXT DEFAULT 'pending',
        driver_lat REAL,
        driver_lng REAL,
        client_phone TEXT,
        driver_phone TEXT,
        client_name TEXT,
        driver_name TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (client_id) REFERENCES users (id),
        FOREIGN KEY (driver_id) REFERENCES users (id)
      )
    ''');

    // App settings table
    await db.execute('''
      CREATE TABLE app_settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    final now = DateTime.now().toIso8601String();
    await db.insert('app_settings', {'key': 'ride_rate_per_km', 'value': '500', 'updated_at': now});
    await db.insert('app_settings', {'key': 'ride_base_fare', 'value': '2000', 'updated_at': now});
    await db.insert('app_settings', {'key': 'product_commission_pct', 'value': '10', 'updated_at': now});
    await db.insert('app_settings', {'key': 'withdrawal_fee', 'value': '500', 'updated_at': now});

    await db.execute('''
      CREATE TABLE coverage_regions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        center_latitude REAL NOT NULL,
        center_longitude REAL NOT NULL,
        radius_km REAL NOT NULL DEFAULT 5,
        is_active INTEGER DEFAULT 1,
        created_at TEXT NOT NULL
      )
    ''');

    // Insert default admin user with hashed password
    // NOTE: Change these credentials before deploying to production.
    // In production, admin should be created via a secure setup flow.
    const defaultAdminEmail = 'admin@pikup.com';
    const defaultAdminPassword = 'admin123'; // MUST be changed on first login
    // Pre-hash the password (SHA-256 with email as salt)
    final hashedAdminPassword = _hashPassword(defaultAdminPassword, defaultAdminEmail);
    await db.insert('users', {
      'name': 'Admin',
      'email': defaultAdminEmail,
      'password': hashedAdminPassword,
      'role': 'admin',
      'created_at': DateTime.now().toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
    });

    // Insert default categories
    final categories = [
      'Electronics',
      'Fashion',
      'Books',
      'Food & Beverages',
      'Wines & Spirits',
      'Health & Beauty',
      'Sports',
      'Home & Garden',
      'Stationery'
    ];

    for (String category in categories) {
      await db.insert('categories', {
        'name': category,
        'created_at': DateTime.now().toIso8601String(),
      });
    }
  }

  Future close() async {
    final db = await instance.database;
    db.close();
  }
}