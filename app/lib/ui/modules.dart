import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import 'attestations/attestations_screen.dart';
import 'camps/camp_screen.dart';
import 'camps/camps_screen.dart';
import 'camps/day_type_screen.dart';
import 'compta/activity_screen.dart';
import 'compta/bank_lines_screen.dart';
import 'compta/books_screen.dart';
import 'compta/categories_screen.dart';
import 'compta/common_activities_screen.dart';
import 'compta/compta_screen.dart';
import 'compta/counterparty_screen.dart';
import 'compta/families_screen.dart';
import 'cu/cu_screen.dart';
import 'dues/dues_screen.dart';
import 'explos/explo_pionnier_screen.dart';
import 'explos/explos_screen.dart';
import 'members/delegates_screen.dart';
import 'members/members_screen.dart';
import 'members/members_year.dart';
import 'members/person_screen.dart';
import 'members/section_screen.dart';
import 'members/years_screen.dart';
import 'rooms/room_list_screen.dart';
import 'rooms/rooms_screen.dart';
import 'sales/sales_screen.dart';
import 'sales/shop_screen.dart';
import 'schedule/schedule_activity_screen.dart';
import 'schedule/schedule_screen.dart';
import 'tasks/fixed_tasks_screen.dart';
import 'tasks/tasks_screen.dart';
import 'tasks/turn_offer.dart';
import 'trainings/training_screen.dart';
import 'trainings/trainings_screen.dart';

/// A page opened over its module with a back button, under the address of the page it opens from.
class ModulePage {
  const ModulePage(this.build, {this.pages = const {}});

  final Widget Function(GoRouterState route) build;

  /// By their path under this page's.
  final Map<String, ModulePage> pages;
}

/// [unitStaffOnly]: on the home page of the unit staff and the administrators alone. [pages]: by their path
/// under the module's.
typedef Module = ({
  String path,
  String crest,
  String name,
  bool unitStaffOnly,
  Widget page,
  Map<String, ModulePage> pages,
});

/// What a member opens from the home page, each under its own address.
final modules = <Module>[
  (
    path: '/compta',
    crest: 'assets/modules/compta.svg',
    name: 'Compta',
    unitStaffOnly: false,
    page: const ComptaScreen(),
    pages: {
      'categories': ModulePage((_) => const CategoriesScreen()),
      'years/:yearId/activities': ModulePage(
        (route) => CommonActivitiesScreen(
          yearId: int.parse(route.pathParameters['yearId']!),
        ),
      ),
      'years/:yearId/families': ModulePage(
        (route) =>
            FamiliesScreen(yearId: int.parse(route.pathParameters['yearId']!)),
        pages: {
          ':family': ModulePage(
            (route) => FamilyScreen(
              yearId: int.parse(route.pathParameters['yearId']!),
              familyKey: route.pathParameters['family']!,
            ),
          ),
        },
      ),
      'sections/:id/years/:yearId': ModulePage(
        (route) => BooksScreen(
          sectionId: int.parse(route.pathParameters['id']!),
          yearId: int.parse(route.pathParameters['yearId']!),
          receipts: route.uri.queryParameters['tab'] == 'receipts',
        ),
        pages: {
          'activities/:activityId': ModulePage(
            (route) => ActivityScreen(
              sectionId: int.parse(route.pathParameters['id']!),
              yearId: int.parse(route.pathParameters['yearId']!),
              activityId: int.parse(route.pathParameters['activityId']!),
            ),
          ),
          'bank-accounts/:accountId': ModulePage(
            (route) => BankLinesScreen(
              sectionId: int.parse(route.pathParameters['id']!),
              yearId: int.parse(route.pathParameters['yearId']!),
              accountId: int.parse(route.pathParameters['accountId']!),
            ),
          ),
          'counterparties/:counterpartyId': ModulePage(
            (route) => CounterpartyScreen(
              sectionId: int.parse(route.pathParameters['id']!),
              yearId: int.parse(route.pathParameters['yearId']!),
              counterpartyId: int.parse(
                route.pathParameters['counterpartyId']!,
              ),
            ),
          ),
        },
      ),
    },
  ),
  (
    path: '/members',
    crest: 'assets/modules/members.svg',
    name: 'Membres',
    unitStaffOnly: false,
    page: const MembersScreen(),
    pages: {
      'delegates': ModulePage(
        (route) => DelegatesScreen(yearId: yearIn(route)),
      ),
      'people/:id': ModulePage(
        (route) => PersonScreen(
          personId: int.parse(route.pathParameters['id']!),
          yearId: yearIn(route),
        ),
      ),
      'years': ModulePage((_) => const YearsScreen()),
      'sections/:id': ModulePage(
        (route) => SectionScreen(
          sectionId: int.parse(route.pathParameters['id']!),
          yearId: yearIn(route),
        ),
      ),
    },
  ),
  (
    path: '/dues',
    crest: 'assets/modules/dues.svg',
    name: 'Cotisations',
    unitStaffOnly: true,
    page: const DuesScreen(),
    pages: {},
  ),
  (
    path: '/attestations',
    crest: 'assets/modules/attestations.svg',
    name: 'Attestations',
    unitStaffOnly: true,
    page: const AttestationsScreen(),
    pages: {},
  ),
  (
    path: '/sales',
    crest: 'assets/modules/sales.svg',
    name: 'Ventes',
    unitStaffOnly: false,
    page: const SalesScreen(),
    pages: {
      'sections/:id': ModulePage(
        (route) =>
            ShopScreen(sectionId: int.parse(route.pathParameters['id']!)),
      ),
    },
  ),
  (
    path: '/rooms',
    crest: 'assets/modules/rooms.svg',
    name: 'Locaux',
    unitStaffOnly: false,
    page: const RoomsScreen(),
    pages: {'list': ModulePage((_) => const RoomListScreen())},
  ),
  (
    path: '/tasks',
    crest: 'assets/modules/tasks.svg',
    name: 'Tâches',
    unitStaffOnly: false,
    page: const TasksScreen(),
    pages: {
      'fixed': ModulePage((_) => const FixedTasksScreen()),
      // From the link and the QR code of an offer (app_state.dart).
      'offers/:token': ModulePage(
        (route) => OfferScreen(token: route.pathParameters['token']!),
      ),
    },
  ),
  (
    path: '/schedule',
    crest: 'assets/modules/schedule.svg',
    name: 'Calendrier',
    unitStaffOnly: false,
    page: const ScheduleScreen(),
    pages: {
      'activities/:id': ModulePage(
        (route) => ScheduleActivityScreen(
          activityId: int.parse(route.pathParameters['id']!),
        ),
      ),
    },
  ),
  (
    path: '/cu',
    crest: 'assets/modules/cu.svg',
    name: 'CU',
    unitStaffOnly: false,
    page: const CuScreen(),
    pages: {},
  ),
  (
    path: '/camps',
    crest: 'assets/modules/camps.svg',
    name: 'Camps',
    unitStaffOnly: false,
    page: const CampsScreen(),
    pages: {
      ':id': ModulePage(
        (route) => CampScreen(campId: int.parse(route.pathParameters['id']!)),
        pages: {
          'day-types/:typeId': ModulePage(
            (route) => DayTypeScreen(
              campId: int.parse(route.pathParameters['id']!),
              dayTypeId: int.parse(route.pathParameters['typeId']!),
            ),
          ),
        },
      ),
    },
  ),
  (
    path: '/trainings',
    crest: 'assets/modules/trainings.svg',
    name: 'Formations',
    unitStaffOnly: false,
    page: const TrainingsScreen(),
    pages: {
      'people/:id': ModulePage(
        (route) =>
            TrainingScreen(personId: int.parse(route.pathParameters['id']!)),
      ),
    },
  ),
  (
    path: '/explos',
    crest: 'assets/modules/explos.svg',
    name: 'Explos π',
    unitStaffOnly: false,
    page: const ExplosScreen(),
    pages: {
      'people/:id': ModulePage(
        (route) => ExploPionnierScreen(
          personId: int.parse(route.pathParameters['id']!),
        ),
      ),
    },
  ),
];

Iterable<Module> modulesOf(User user) =>
    modules.where((m) => !m.unitStaffOnly || user.unitStaff || user.isAdmin);
