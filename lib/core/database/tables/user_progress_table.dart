import 'package:drift/drift.dart';

/// Drift table storing the user's gamification level, XP, and cosmetic unlocks.
@DataClassName('UserProgressTableData')
class UserProgressTable extends Table {
  @override
  String get tableName => 'user_progress';

  TextColumn get id => text()();
  IntColumn get totalXp => integer().withDefault(const Constant(0))();
  IntColumn get currentLevel => integer().withDefault(const Constant(1))();
  IntColumn get currentLevelXp => integer().withDefault(const Constant(0))();
  IntColumn get xpToNextLevel => integer().withDefault(const Constant(100))();
  IntColumn get skillPoints => integer().withDefault(const Constant(0))();
  TextColumn get unlockedCosmeticsJson =>
      text().withDefault(const Constant('[]'))();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}
