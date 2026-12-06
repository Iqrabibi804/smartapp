import 'package:flutter_test/flutter_test.dart';
import 'package:smartmap_ai/features/reviews/services/blocked_users.dart';

void main() {
  group('BlockedUsers', () {
    test('starts empty and blocks/unblocks without mutating the original', () {
      const a = BlockedUsers();
      final b = a.block('u1', 'Ali');
      expect(a.isEmpty, isTrue);
      expect(b.isBlocked('u1'), isTrue);
      expect(b.entries['u1'], 'Ali');
      final c = b.unblock('u1');
      expect(c.isBlocked('u1'), isFalse);
      expect(b.isBlocked('u1'), isTrue);
    });

    test('blocking is idempotent and ignores empty ids', () {
      final b = const BlockedUsers().block('u1', 'Ali').block('u1', 'Ali').block('', 'x');
      expect(b.length, 1);
    });

    test('unblocking someone not blocked returns the same instance', () {
      final b = const BlockedUsers().block('u1', 'Ali');
      expect(identical(b.unblock('zzz'), b), isTrue);
    });

    test('hideBlocked removes only blocked authors and keeps order', () {
      final b = const BlockedUsers().block('bad', 'Bad');
      final items = [('1', 'a'), ('2', 'bad'), ('3', 'c'), ('4', 'bad')];
      final shown = b.hideBlocked(items, (r) => r.$2).map((r) => r.$1).toList();
      expect(shown, ['1', '3']);
    });

    test('json round trip, and corrupt input degrades to empty', () {
      final b = const BlockedUsers().block('u1', 'Ali').block('u2', 'Sana');
      final back = BlockedUsers.fromJson(b.toJson());
      expect(back.entries, equals({'u1': 'Ali', 'u2': 'Sana'}));
      expect(BlockedUsers.fromJson(null).isEmpty, isTrue);
      expect(BlockedUsers.fromJson('garbage').isEmpty, isTrue);
      expect(BlockedUsers.fromJson({'u1': 5, 3: 'x', '': 'y'}).isEmpty, isTrue);
    });
  });
}
