/// Pure pagination window for very large home event lists.
///
/// The data layer still owns the full sorted list; the widget only materializes
/// a bounded prefix so 50k-event libraries do not create tens of thousands of
/// card elements before the user scrolls.
class EventPageSlice<T> {
  const EventPageSlice({
    required this.start,
    required this.items,
    required this.hasMore,
    required this.totalCount,
    required this.limit,
  });

  final int start;
  final List<T> items;
  final bool hasMore;
  final int totalCount;
  final int limit;
}

class EventPager {
  const EventPager._();

  static const int initialPageSize = 60;
  static const int pageIncrement = 60;

  static int normalizeLimit(int limit) {
    if (limit < initialPageSize) {
      return initialPageSize;
    }
    return limit;
  }

  static int nextLimit(int currentLimit, {int? totalCount}) {
    final next = normalizeLimit(currentLimit) + pageIncrement;
    if (totalCount != null && next > totalCount) {
      return totalCount < initialPageSize ? initialPageSize : totalCount;
    }
    return next;
  }

  static EventPageSlice<T> slice<T>(
    List<T> events, {
    int limit = initialPageSize,
  }) {
    final safeLimit = normalizeLimit(limit);
    if (events.length <= safeLimit) {
      return EventPageSlice<T>(
        start: 0,
        items: events,
        hasMore: false,
        totalCount: events.length,
        limit: safeLimit,
      );
    }
    return EventPageSlice<T>(
      start: 0,
      items: List<T>.unmodifiable(events.take(safeLimit)),
      hasMore: true,
      totalCount: events.length,
      limit: safeLimit,
    );
  }
}
