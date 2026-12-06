import 'package:docsbuddy/core/data/api/api_family.dart';
import 'package:docsbuddy/core/error/app_failure.dart';
import 'package:docsbuddy/features/catalog/data/api_catalog_repository.dart';
import 'package:docsbuddy/features/catalog/domain/catalog_inputs.dart';
import 'package:docsbuddy/features/catalog/domain/catalog_models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../core/data/api/api_test_support.dart';

const team = '019a0000-0000-7000-8000-000000000001';

Map<String, Object?> assetJson({String id = 'a1', Map<String, Object?>? room}) => {
      'id': id,
      'teamId': team,
      'name': 'Bedroom AC',
      'typeGroup': 'appliance',
      'categoryId': '019a0000-0000-7000-8000-0000000000c1',
      'categoryName': 'Air Conditioner',
      'customType': null,
      'room': room,
      'brand': 'Daikin',
      'purchaseDate': '2026-05-18',
      'purchasePrice': 4200.75,
      'properties': [
        {'label': 'Tonnage', 'value': '1.5 Ton'},
        {'label': 'Colour', 'value': 'White'},
      ],
      'imageUrl': '/api/v1/docsbuddy/files/f1?e=9999999999&s=abc',
    };

ApiCatalogRepository catalog(({dynamic client, dynamic session, List<Sent> log}) api) =>
    ApiCatalogRepository(api.client, ApiFamily(api.client), clock: () => DateTime(2026, 12, 6));

({dynamic client, dynamic session, List<Sent> log}) server(Answer extra) => apiWith((r) {
      if (r.path == '/api/v1/auth/me') return json({'activeTeamId': team, 'teams': [{'id': team}]});
      return extra(r);
    }, signedIn: tokens());

void main() {
  test('works in the family the server says is active, and keeps what was written in order', () async {
    final api = server((r) {
      expect(r.path, '/api/v1/teams/$team/docsbuddy/assets');
      return json({'items': [assetJson(room: {'id': 'r1', 'name': 'Kitchen'})]});
    });
    final assets = await catalog(api).assets();
    final asset = assets.single;
    expect(asset.category, AssetCategoryKind.appliance);
    expect(asset.categoryName, 'Air Conditioner');
    expect(asset.locationName, 'Kitchen');
    expect(asset.purchasePrice, 4200.75);
    expect(asset.properties.keys.toList(), ['Tonnage', 'Colour']);
    expect(asset.imageUrl, 'https://api.example.test/api/v1/docsbuddy/files/f1?e=9999999999&s=abc');
  });

  test('sends a thing as the server takes it: only a type of the catalogue is sent by its id', () async {
    final bodies = <Map<String, Object?>>[];
    final api = server((r) {
      bodies.add((r.body as Map).cast<String, Object?>());
      return json(assetJson(), 201);
    });
    final repo = catalog(api);
    await repo.addAsset(AssetInput(
      name: ' Bedroom AC ',
      category: AssetCategoryKind.appliance,
      categoryId: '019a0000-0000-7000-8000-0000000000c1',
      locationName: ' Kitchen ',
      purchaseDate: DateTime(2026, 5, 18),
      purchasePrice: 4200.75,
      properties: const {'Tonnage': '1.5 Ton'},
    ));
    await repo.addAsset(const AssetInput(name: 'Lamp', category: AssetCategoryKind.other, categoryId: 'fallback-lamp', typeName: 'Lamp'));
    expect(bodies[0], containsPair('categoryId', '019a0000-0000-7000-8000-0000000000c1'));
    expect(bodies[0], containsPair('roomName', 'Kitchen'));
    expect(bodies[0], containsPair('purchaseDate', '2026-05-18'));
    expect(bodies[0]['properties'], [
      {'label': 'Tonnage', 'value': '1.5 Ton'}
    ]);
    expect(bodies[1], containsPair('categoryId', null));
    expect(bodies[1], containsPair('customType', 'Lamp'));
    expect(bodies[1], containsPair('roomName', null));
  });

  Map<String, Object?> dateJson({String due = '2026-12-20'}) => {
        'id': 'd1',
        'assetId': 'a1',
        'assetName': 'Bedroom AC',
        'assetImageUrl': null,
        'kind': 'amc',
        'label': 'AMC',
        'dueDate': due,
        'recurrence': 'half_yearly',
        'notifyOffsets': null,
      };

  test('marks a date done by the date the person saw, and learns the next', () async {
    final api = server((r) {
      if (r.method == 'GET') return json({'items': [dateJson()]});
      expect(r.path, '/api/v1/teams/$team/docsbuddy/reminders/d1/complete');
      expect(r.body, {'dueDate': '2026-12-20'});
      return json({'completion': {}, 'reminder': dateJson(due: '2027-06-20')});
    });
    final repo = catalog(api);
    final dates = await repo.upcomingReminders();
    expect(dates.single.recurrence, Recurrence.halfYearly);
    expect(dates.single.notifyOffsets, [30, 7, 1]);
    await repo.completeReminder('d1');
  });

  test('finds the date a person never looked at before it marks it done', () async {
    final api = server((r) {
      if (r.method == 'GET') return json({'items': [dateJson()]});
      return json({'completion': {}, 'reminder': dateJson(due: '2027-06-20')});
    });
    await catalog(api).completeReminder('d1');
    expect(api.log.map((r) => r.method).toList().sublist(api.log.length - 2), ['GET', 'POST']);
  });

  test('tells a second tap that the date was changed or done already', () async {
    final api = server((r) {
      if (r.method == 'GET') return json({'items': [dateJson()]});
      return refused(409, 'conflict', 'This was changed or done already. Look again.');
    });
    final repo = catalog(api);
    await repo.upcomingReminders();
    await expectLater(repo.completeReminder('d1'), throwsA(isA<ValidationFailure>()));
  });

  test('asks the server for what is due within the days, without a limit of its own', () async {
    final api = server((r) => json({'items': <Object>[]}));
    await catalog(api).upcomingReminders(withinDays: 400);
    final asked = api.log.last;
    expect(asked.query, {'status': 'open', 'dueBefore': '2028-01-10'});
  });

  test('makes a family of one\'s own when the person has none', () async {
    var made = false;
    final api = apiWith((r) {
      if (r.path == '/api/v1/auth/me') return json({'activeTeamId': null, 'teams': made ? [{'id': team}] : <Object>[]});
      if (r.path == '/api/v1/docsbuddy/home') {
        made = true;
        return json({'teamId': team});
      }
      expect(r.path, startsWith('/api/v1/teams/$team/'));
      return json({'items': <Object>[]});
    }, signedIn: tokens());
    expect(await catalog(api).locations(), isEmpty);
    expect(made, isTrue);
  });
}
