import 'package:sqflite/sqflite.dart' show DatabaseFactory;
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

/// Web: SQLite у WebAssembly (sqlite3.wasm + sqflite_sw.js у папці web/).
DatabaseFactory platformDatabaseFactory() => databaseFactoryFfiWeb;
