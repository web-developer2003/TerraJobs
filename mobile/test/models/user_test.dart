import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/models/user.dart';

void main() {
  group('AppUser.fromJson — avatar + last_name (Phase F, Task F5)', () {
    test('parses avatar (absolute URL) and last_name', () {
      final u = AppUser.fromJson({
        'id': 7,
        'phone': '+998901112233',
        'role': 'worker',
        'first_name': 'Ali',
        'last_name': 'Valiyev',
        'avatar': 'https://cdn.example.com/avatars/2026/07/ali.jpg',
      });

      expect(u.firstName, 'Ali');
      expect(u.lastName, 'Valiyev');
      expect(u.avatarUrl, 'https://cdn.example.com/avatars/2026/07/ali.jpg');
      expect(u.fullName, 'Ali Valiyev');
    });

    test('tolerates missing avatar and last_name (back-compat: nulls)', () {
      final u = AppUser.fromJson({
        'id': 1,
        'phone': '+998900000000',
        'role': 'hirer',
        'first_name': 'Bek',
      });

      expect(u.lastName, isNull);
      expect(u.avatarUrl, isNull);
      expect(u.fullName, 'Bek'); // first name only
    });

    test('treats empty-string avatar / last_name as null', () {
      final u = AppUser.fromJson({
        'id': 2,
        'phone': '+998900000001',
        'role': 'worker',
        'first_name': 'Dilnoza',
        'last_name': '',
        'avatar': '',
      });

      expect(u.lastName, isNull);
      expect(u.avatarUrl, isNull);
      expect(u.fullName, 'Dilnoza');
    });

    test('copyWith(clearAvatar: true) nulls the avatar, keeps other fields', () {
      final u = AppUser(
        id: 3,
        phone: '+998900000002',
        role: 'worker',
        firstName: 'Rustam',
        lastName: 'Karimov',
        avatarUrl: 'https://cdn.example.com/a.jpg',
      );

      final cleared = u.copyWith(clearAvatar: true);
      expect(cleared.avatarUrl, isNull);
      expect(cleared.firstName, 'Rustam');
      expect(cleared.lastName, 'Karimov');
      expect(cleared.phone, '+998900000002');
    });
  });
}
