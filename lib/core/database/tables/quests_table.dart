import 'package:drift/drift.dart';

/// Drift table storing daily, weekly, and milestone gamification quests.
@DataClassName('QuestTableData')
class QuestsTable extends Table {
  @override
  String get tableName => 'quests';

  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get questType => text()();
  IntColumn get targetCount => integer().withDefault(const Constant(1))();
  IntColumn get currentCount => integer().withDefault(const Constant(0))();
  IntColumn get xpReward => integer().withDefault(const Constant(25))();
  TextColumn get status => text().withDefault(const Constant('active'))();
  DateTimeColumn get expiresAt => dateTime().nullable()();
  DateTimeColumn get completedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}
