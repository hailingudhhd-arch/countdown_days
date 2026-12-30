import 'package:countdown_days/features/countdowns/domain/event_paging.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('small event lists render fully without a load-more flag', () {
    final events = List<int>.generate(12, (i) => i);
    final page = EventPager.slice(events);
    expect(page.items, events);
    expect(page.hasMore, isFalse);
    expect(page.limit, EventPager.initialPageSize);
  });

  test('50k library is capped to the initial page', () {
    final events = List<int>.generate(50000, (i) => i);
    final page = EventPager.slice(events);
    expect(page.items, hasLength(EventPager.initialPageSize));
    expect(page.items.last, EventPager.initialPageSize - 1);
    expect(page.hasMore, isTrue);
    expect(page.totalCount, 50000);
  });

  test('next limit advances by one page and clamps at total', () {
    var limit = EventPager.initialPageSize;
    limit = EventPager.nextLimit(limit);
    expect(limit, EventPager.initialPageSize + EventPager.pageIncrement);
    expect(EventPager.nextLimit(limit, totalCount: 100), 100);
    expect(
      EventPager.nextLimit(50000, totalCount: 100),
      lessThanOrEqualTo(50000),
    );
  });

  test('invalid limits normalize to the initial page size', () {
    expect(EventPager.normalizeLimit(0), EventPager.initialPageSize);
    expect(EventPager.normalizeLimit(-10), EventPager.initialPageSize);
  });
}
