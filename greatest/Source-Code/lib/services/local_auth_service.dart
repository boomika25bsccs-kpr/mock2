import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _usersKey = 'networknook.local_users.v1';
const _sessionKey = 'networknook.local_session.v1';
const _passwordIterations = 100000;
const _passwordSaltLength = 16;

class LocalUser {
  const LocalUser({required this.name, required this.email});

  final String name;
  final String email;

  String get firstName => name.trim().split(RegExp(r'\s+')).first;

  String get initials => name
      .trim()
      .split(RegExp(r'\s+'))
      .take(2)
      .map((part) => part[0].toUpperCase())
      .join();
}

class AuthException implements Exception {
  const AuthException(this.message);

  final String message;

  @override
  String toString() => message;
}

class LocalAuthService {
  Future<LocalUser> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    final trimmedName = name.trim();
    final normalizedEmail = _normalizeEmail(email);
    _validateAccount(trimmedName, normalizedEmail, password);

    final preferences = await SharedPreferences.getInstance();
    final users = _readUsers(preferences);
    if (users.containsKey(normalizedEmail)) {
      throw const AuthException('An account with this email already exists.');
    }

    final salt = _secureRandomBytes(_passwordSaltLength);
    final passwordHash = _derivePasswordHash(password, salt);
    final user = LocalUser(name: trimmedName, email: normalizedEmail);
    users[normalizedEmail] = {
      'name': user.name,
      'salt': base64Encode(salt),
      'passwordHash': base64Encode(passwordHash),
    };

    if (!await preferences.setString(_usersKey, jsonEncode(users))) {
      throw const AuthException('Could not save the account on this device.');
    }
    await _saveSession(preferences, normalizedEmail);
    return user;
  }

  Future<LocalUser> signIn({
    required String email,
    required String password,
  }) async {
    final normalizedEmail = _normalizeEmail(email);
    final preferences = await SharedPreferences.getInstance();
    final users = _readUsers(preferences);
    final storedRecord = users[normalizedEmail];
    if (storedRecord == null) {
      throw const AuthException('Email or password is incorrect.');
    }

    final record = _readUserRecord(storedRecord);
    late final List<int> salt;
    late final List<int> expectedHash;
    try {
      salt = base64Decode(record['salt']!);
      expectedHash = base64Decode(record['passwordHash']!);
    } on FormatException {
      throw const AuthException('Saved account data is invalid.');
    }
    if (salt.length != _passwordSaltLength || expectedHash.length != 32) {
      throw const AuthException('Saved account data is invalid.');
    }
    final actualHash = _derivePasswordHash(password, salt);
    if (!_constantTimeEquals(expectedHash, actualHash)) {
      throw const AuthException('Email or password is incorrect.');
    }

    await _saveSession(preferences, normalizedEmail);
    return LocalUser(name: record['name']!, email: normalizedEmail);
  }

  Future<LocalUser?> currentUser() async {
    final preferences = await SharedPreferences.getInstance();
    final email = preferences.getString(_sessionKey);
    if (email == null) return null;

    final record = _readUsers(preferences)[email];
    if (record == null) {
      if (!await preferences.remove(_sessionKey)) {
        throw const AuthException('Could not clear an invalid local session.');
      }
      return null;
    }

    final user = _readUserRecord(record);
    return LocalUser(name: user['name']!, email: email);
  }

  Future<void> signOut() async {
    final preferences = await SharedPreferences.getInstance();
    if (!await preferences.remove(_sessionKey)) {
      throw const AuthException('Could not sign out. Please try again.');
    }
  }

  Future<void> _saveSession(SharedPreferences preferences, String email) async {
    if (!await preferences.setString(_sessionKey, email)) {
      throw const AuthException(
        'Your account is saved, but this device could not start your session. Please sign in.',
      );
    }
  }

  static Map<String, dynamic> _readUsers(SharedPreferences preferences) {
    final encodedUsers = preferences.getString(_usersKey);
    if (encodedUsers == null) return {};

    final decodedUsers = jsonDecode(encodedUsers);
    if (decodedUsers is! Map<String, dynamic>) {
      throw const AuthException('Saved account data is invalid.');
    }
    return decodedUsers;
  }

  static Map<String, String> _readUserRecord(Object? value) {
    if (value is! Map<String, dynamic> ||
        value['name'] is! String ||
        (value['name'] as String).trim().isEmpty ||
        value['salt'] is! String ||
        value['passwordHash'] is! String) {
      throw const AuthException('Saved account data is invalid.');
    }
    return {
      'name': value['name'] as String,
      'salt': value['salt'] as String,
      'passwordHash': value['passwordHash'] as String,
    };
  }

  static String _normalizeEmail(String email) => email.trim().toLowerCase();

  static void _validateAccount(String name, String email, String password) {
    if (name.isEmpty) {
      throw const AuthException('Enter your name.');
    }
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      throw const AuthException('Enter a valid email address.');
    }
    if (password.length < 8) {
      throw const AuthException('Use a password with at least 8 characters.');
    }
  }

  static List<int> _secureRandomBytes(int length) {
    final random = Random.secure();
    return List<int>.generate(length, (_) => random.nextInt(256));
  }

  static List<int> _derivePasswordHash(String password, List<int> salt) {
    final hmac = Hmac(sha256, utf8.encode(password));
    final firstBlock = Uint8List(salt.length + 4)
      ..setRange(0, salt.length, salt)
      ..[salt.length + 3] = 1;
    var current = hmac.convert(firstBlock).bytes;
    final result = List<int>.of(current);

    for (var iteration = 1; iteration < _passwordIterations; iteration++) {
      current = hmac.convert(current).bytes;
      for (var index = 0; index < result.length; index++) {
        result[index] ^= current[index];
      }
    }
    return result;
  }

  static bool _constantTimeEquals(List<int> first, List<int> second) {
    if (first.length != second.length) return false;

    var difference = 0;
    for (var index = 0; index < first.length; index++) {
      difference |= first[index] ^ second[index];
    }
    return difference == 0;
  }
}
