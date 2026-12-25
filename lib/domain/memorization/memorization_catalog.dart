import 'memory_models.dart';

/// All 9 memorization topics from Appendix A in presentation order.
const List<MemoryTopic> memoryTopics = <MemoryTopic>[
  MemoryTopic(id: MemoryTopicId.future, title: 'Будущее'),
  MemoryTopic(id: MemoryTopicId.family, title: 'Семья'),
  MemoryTopic(id: MemoryTopicId.god, title: 'Бог'),
  MemoryTopic(id: MemoryTopicId.prayer, title: 'Молитва'),
  MemoryTopic(id: MemoryTopicId.jesus, title: 'Иисус Христос'),
  MemoryTopic(id: MemoryTopicId.kingdom, title: 'Царство Бога'),
  MemoryTopic(id: MemoryTopicId.suffering, title: 'Страдания'),
  MemoryTopic(id: MemoryTopicId.death, title: 'Смерть'),
  MemoryTopic(id: MemoryTopicId.religion, title: 'Религия'),
];

/// All 34 numbered truths (`1..34`) from Appendix A.
const List<MemoryTruth> memoryTruths = <MemoryTruth>[
  // Будущее (1–5)
  MemoryTruth(
    number: 1,
    topicId: MemoryTopicId.future,
    statement: 'Происходящее в мире указывает на то, что скоро всё изменится',
  ),
  MemoryTruth(
    number: 2,
    topicId: MemoryTopicId.future,
    statement: 'Наша планета никогда не будет уничтожена',
  ),
  MemoryTruth(
    number: 3,
    topicId: MemoryTopicId.future,
    statement: 'Экология планеты будет восстановлена',
  ),
  MemoryTruth(
    number: 4,
    topicId: MemoryTopicId.future,
    statement: 'У всех будет идеальное здоровье',
  ),
  MemoryTruth(
    number: 5,
    topicId: MemoryTopicId.future,
    statement: 'Вы сможете вечно жить на земле',
  ),

  // Семья (6–9)
  MemoryTruth(
    number: 6,
    topicId: MemoryTopicId.family,
    statement: 'Муж должен любить свою жену, «как самого себя»',
  ),
  MemoryTruth(
    number: 7,
    topicId: MemoryTopicId.family,
    statement: 'Жена должна «глубоко уважать своего мужа»',
  ),
  MemoryTruth(
    number: 8,
    topicId: MemoryTopicId.family,
    statement: 'Муж и жена должны быть верны друг другу',
  ),
  MemoryTruth(
    number: 9,
    topicId: MemoryTopicId.family,
    statement: 'Детей, которые слушаются родителей и уважают их, ждёт счастливое будущее',
  ),

  // Бог (10–13)
  MemoryTruth(
    number: 10,
    topicId: MemoryTopicId.god,
    statement: 'У Бога есть имя',
  ),
  MemoryTruth(
    number: 11,
    topicId: MemoryTopicId.god,
    statement: 'У Бога есть для людей важное послание',
  ),
  MemoryTruth(
    number: 12,
    topicId: MemoryTopicId.god,
    statement: 'Бог справедливый и непредвзятый',
  ),
  MemoryTruth(
    number: 13,
    topicId: MemoryTopicId.god,
    statement: 'Бог хочет нам помочь',
  ),

  // Молитва (14–16)
  MemoryTruth(
    number: 14,
    topicId: MemoryTopicId.prayer,
    statement: 'Бог хочет, чтобы мы ему молились',
  ),
  MemoryTruth(
    number: 15,
    topicId: MemoryTopicId.prayer,
    statement: 'В Библии объясняется, как правильно молиться',
  ),
  MemoryTruth(
    number: 16,
    topicId: MemoryTopicId.prayer,
    statement: 'Молиться нужно как можно чаще',
  ),

  // Иисус Христос (17–20)
  MemoryTruth(
    number: 17,
    topicId: MemoryTopicId.jesus,
    statement:
        'Иисус Христос — великий учитель, и его советы до сих пор актуальны',
  ),
  MemoryTruth(
    number: 18,
    topicId: MemoryTopicId.jesus,
    statement: 'Иисус Христос предсказал многое из того, что мы видим вокруг',
  ),
  MemoryTruth(
    number: 19,
    topicId: MemoryTopicId.jesus,
    statement: 'Иисус Христос — Сын Бога',
  ),
  MemoryTruth(
    number: 20,
    topicId: MemoryTopicId.jesus,
    statement: 'Иисус Христос — не Бог',
  ),

  // Царство Бога (21–23)
  MemoryTruth(
    number: 21,
    topicId: MemoryTopicId.kingdom,
    statement: 'Царство Бога — это реальное правительство на небе',
  ),
  MemoryTruth(
    number: 22,
    topicId: MemoryTopicId.kingdom,
    statement: 'На смену всем человеческим правительствам придёт Царство Бога',
  ),
  MemoryTruth(
    number: 23,
    topicId: MemoryTopicId.kingdom,
    statement: 'Только Царство Бога способно решить все проблемы человечества',
  ),

  // Страдания (24–27)
  MemoryTruth(
    number: 24,
    topicId: MemoryTopicId.suffering,
    statement: 'Бог не виновен в наших страданиях',
  ),
  MemoryTruth(
    number: 25,
    topicId: MemoryTopicId.suffering,
    statement: 'Миром правит Сатана',
  ),
  MemoryTruth(
    number: 26,
    topicId: MemoryTopicId.suffering,
    statement: 'Богу больно смотреть на наши страдания, и он хочет нам помочь',
  ),
  MemoryTruth(
    number: 27,
    topicId: MemoryTopicId.suffering,
    statement: 'Скоро Бог покончит со страданиями',
  ),

  // Смерть (28–31)
  MemoryTruth(
    number: 28,
    topicId: MemoryTopicId.death,
    statement:
        'Когда человек умирает, он перестаёт существовать; умершие не страдают',
  ),
  MemoryTruth(
    number: 29,
    topicId: MemoryTopicId.death,
    statement: 'Умершие не могут нам ни помочь, ни навредить',
  ),
  MemoryTruth(
    number: 30,
    topicId: MemoryTopicId.death,
    statement: 'Близкие люди, которых мы потеряли, вернутся к жизни',
  ),
  MemoryTruth(
    number: 31,
    topicId: MemoryTopicId.death,
    statement: 'Скоро «смерти больше не будет»',
  ),

  // Религия (32–34)
  MemoryTruth(
    number: 32,
    topicId: MemoryTopicId.religion,
    statement: 'Бог одобряет не все религии',
  ),
  MemoryTruth(
    number: 33,
    topicId: MemoryTopicId.religion,
    statement: 'Бог ненавидит лицемерие',
  ),
  MemoryTruth(
    number: 34,
    topicId: MemoryTopicId.religion,
    statement: 'Отличительная черта истинной религии — это любовь',
  ),
];

/// All 73 unique scripture cards covering the 34 truths of Appendix A.
const List<MemoryCard> memorizationCards = <MemoryCard>[
  // --- БУДУЩЕЕ ---
  MemoryCard(
    id: '40_24_3-7-8',
    bookId: 40,
    chapter: 24,
    verses: <int>[3, 7, 8],
    topicIds: <MemoryTopicId>[MemoryTopicId.future],
    truthNumbers: <int>[1],
    truthSummaries: <String>[
      'Происходящее в мире указывает на то, что скоро всё изменится',
    ],
  ),
  MemoryCard(
    id: '42_21_10-11',
    bookId: 42,
    chapter: 21,
    verses: <int>[10, 11],
    topicIds: <MemoryTopicId>[MemoryTopicId.future, MemoryTopicId.jesus],
    truthNumbers: <int>[1, 18],
    truthSummaries: <String>[
      'Происходящее в мире указывает на то, что скоро всё изменится',
      'Иисус Христос предсказал многое из того, что мы видим вокруг',
    ],
  ),
  MemoryCard(
    id: '55_3_1-2-3-4-5',
    bookId: 55,
    chapter: 3,
    verses: <int>[1, 2, 3, 4, 5],
    topicIds: <MemoryTopicId>[MemoryTopicId.future],
    truthNumbers: <int>[1],
    truthSummaries: <String>[
      'Происходящее в мире указывает на то, что скоро всё изменится',
    ],
  ),
  MemoryCard(
    id: '19_104_5',
    bookId: 19,
    chapter: 104,
    verses: <int>[5],
    topicIds: <MemoryTopicId>[MemoryTopicId.future],
    truthNumbers: <int>[2],
    truthSummaries: <String>['Наша планета никогда не будет уничтожена'],
  ),
  MemoryCard(
    id: '21_1_4',
    bookId: 21,
    chapter: 1,
    verses: <int>[4],
    topicIds: <MemoryTopicId>[MemoryTopicId.future],
    truthNumbers: <int>[2],
    truthSummaries: <String>['Наша планета никогда не будет уничтожена'],
  ),
  MemoryCard(
    id: '23_35_1-2',
    bookId: 23,
    chapter: 35,
    verses: <int>[1, 2],
    topicIds: <MemoryTopicId>[MemoryTopicId.future],
    truthNumbers: <int>[3],
    truthSummaries: <String>['Экология планеты будет восстановлена'],
  ),
  MemoryCard(
    id: '66_11_18',
    bookId: 66,
    chapter: 11,
    verses: <int>[18],
    topicIds: <MemoryTopicId>[MemoryTopicId.future],
    truthNumbers: <int>[3],
    truthSummaries: <String>['Экология планеты будет восстановлена'],
  ),
  MemoryCard(
    id: '23_33_24',
    bookId: 23,
    chapter: 33,
    verses: <int>[24],
    topicIds: <MemoryTopicId>[MemoryTopicId.future],
    truthNumbers: <int>[4],
    truthSummaries: <String>['У всех будет идеальное здоровье'],
  ),
  MemoryCard(
    id: '23_35_5-6',
    bookId: 23,
    chapter: 35,
    verses: <int>[5, 6],
    topicIds: <MemoryTopicId>[MemoryTopicId.future],
    truthNumbers: <int>[4],
    truthSummaries: <String>['У всех будет идеальное здоровье'],
  ),
  MemoryCard(
    id: '19_37_29',
    bookId: 19,
    chapter: 37,
    verses: <int>[29],
    topicIds: <MemoryTopicId>[MemoryTopicId.future],
    truthNumbers: <int>[5],
    truthSummaries: <String>['Вы сможете вечно жить на земле'],
  ),
  MemoryCard(
    id: '40_5_5',
    bookId: 40,
    chapter: 5,
    verses: <int>[5],
    topicIds: <MemoryTopicId>[MemoryTopicId.future],
    truthNumbers: <int>[5],
    truthSummaries: <String>['Вы сможете вечно жить на земле'],
  ),

  // --- СЕМЬЯ ---
  MemoryCard(
    id: '49_5_33',
    bookId: 49,
    chapter: 5,
    verses: <int>[33],
    topicIds: <MemoryTopicId>[MemoryTopicId.family],
    truthNumbers: <int>[6, 7],
    truthSummaries: <String>[
      'Муж должен любить свою жену, «как самого себя»',
      'Жена должна «глубоко уважать своего мужа»',
    ],
  ),
  MemoryCard(
    id: '51_3_19',
    bookId: 51,
    chapter: 3,
    verses: <int>[19],
    topicIds: <MemoryTopicId>[MemoryTopicId.family],
    truthNumbers: <int>[6],
    truthSummaries: <String>['Муж должен любить свою жену, «как самого себя»'],
  ),
  MemoryCard(
    id: '51_3_18',
    bookId: 51,
    chapter: 3,
    verses: <int>[18],
    topicIds: <MemoryTopicId>[MemoryTopicId.family],
    truthNumbers: <int>[7],
    truthSummaries: <String>['Жена должна «глубоко уважать своего мужа»'],
  ),
  MemoryCard(
    id: '39_2_16',
    bookId: 39,
    chapter: 2,
    verses: <int>[16],
    topicIds: <MemoryTopicId>[MemoryTopicId.family],
    truthNumbers: <int>[8],
    truthSummaries: <String>['Муж и жена должны быть верны друг другу'],
  ),
  MemoryCard(
    id: '40_19_4-5-6-9',
    bookId: 40,
    chapter: 19,
    verses: <int>[4, 5, 6, 9],
    topicIds: <MemoryTopicId>[MemoryTopicId.family],
    truthNumbers: <int>[8],
    truthSummaries: <String>['Муж и жена должны быть верны друг другу'],
  ),
  MemoryCard(
    id: '58_13_4',
    bookId: 58,
    chapter: 13,
    verses: <int>[4],
    topicIds: <MemoryTopicId>[MemoryTopicId.family],
    truthNumbers: <int>[8],
    truthSummaries: <String>['Муж и жена должны быть верны друг другу'],
  ),
  MemoryCard(
    id: '20_1_8-9',
    bookId: 20,
    chapter: 1,
    verses: <int>[8, 9],
    topicIds: <MemoryTopicId>[MemoryTopicId.family],
    truthNumbers: <int>[9],
    truthSummaries: <String>[
      'Детей, которые слушаются родителей и уважают их, ждёт счастливое будущее',
    ],
  ),
  MemoryCard(
    id: '49_6_1-2-3',
    bookId: 49,
    chapter: 6,
    verses: <int>[1, 2, 3],
    topicIds: <MemoryTopicId>[MemoryTopicId.family],
    truthNumbers: <int>[9],
    truthSummaries: <String>[
      'Детей, которые слушаются родителей и уважают их, ждёт счастливое будущее',
    ],
  ),

  // --- БОГ ---
  MemoryCard(
    id: '19_83_18',
    bookId: 19,
    chapter: 83,
    verses: <int>[18],
    topicIds: <MemoryTopicId>[MemoryTopicId.god],
    truthNumbers: <int>[10],
    truthSummaries: <String>['У Бога есть имя'],
  ),
  MemoryCard(
    id: '24_10_10',
    bookId: 24,
    chapter: 10,
    verses: <int>[10],
    topicIds: <MemoryTopicId>[MemoryTopicId.god],
    truthNumbers: <int>[10],
    truthSummaries: <String>['У Бога есть имя'],
  ),
  MemoryCard(
    id: '55_3_16-17',
    bookId: 55,
    chapter: 3,
    verses: <int>[16, 17],
    topicIds: <MemoryTopicId>[MemoryTopicId.god],
    truthNumbers: <int>[11],
    truthSummaries: <String>['У Бога есть для людей важное послание'],
  ),
  MemoryCard(
    id: '61_1_20-21',
    bookId: 61,
    chapter: 1,
    verses: <int>[20, 21],
    topicIds: <MemoryTopicId>[MemoryTopicId.god],
    truthNumbers: <int>[11],
    truthSummaries: <String>['У Бога есть для людей важное послание'],
  ),
  MemoryCard(
    id: '5_10_17',
    bookId: 5,
    chapter: 10,
    verses: <int>[17],
    topicIds: <MemoryTopicId>[MemoryTopicId.god],
    truthNumbers: <int>[12],
    truthSummaries: <String>['Бог справедливый и непредвзятый'],
  ),
  MemoryCard(
    id: '44_10_34-35',
    bookId: 44,
    chapter: 10,
    verses: <int>[34, 35],
    topicIds: <MemoryTopicId>[MemoryTopicId.god],
    truthNumbers: <int>[12],
    truthSummaries: <String>['Бог справедливый и непредвзятый'],
  ),
  MemoryCard(
    id: '19_46_1',
    bookId: 19,
    chapter: 46,
    verses: <int>[1],
    topicIds: <MemoryTopicId>[MemoryTopicId.god],
    truthNumbers: <int>[13],
    truthSummaries: <String>['Бог хочет нам помочь'],
  ),
  MemoryCard(
    id: '19_145_18-19',
    bookId: 19,
    chapter: 145,
    verses: <int>[18, 19],
    topicIds: <MemoryTopicId>[MemoryTopicId.god],
    truthNumbers: <int>[13],
    truthSummaries: <String>['Бог хочет нам помочь'],
  ),

  // --- МОЛИТВА ---
  MemoryCard(
    id: '19_62_8',
    bookId: 19,
    chapter: 62,
    verses: <int>[8],
    topicIds: <MemoryTopicId>[MemoryTopicId.prayer],
    truthNumbers: <int>[14],
    truthSummaries: <String>['Бог хочет, чтобы мы ему молились'],
  ),
  MemoryCard(
    id: '19_65_2',
    bookId: 19,
    chapter: 65,
    verses: <int>[2],
    topicIds: <MemoryTopicId>[MemoryTopicId.prayer],
    truthNumbers: <int>[14],
    truthSummaries: <String>['Бог хочет, чтобы мы ему молились'],
  ),
  MemoryCard(
    id: '60_5_7',
    bookId: 60,
    chapter: 5,
    verses: <int>[7],
    topicIds: <MemoryTopicId>[MemoryTopicId.prayer],
    truthNumbers: <int>[14],
    truthSummaries: <String>['Бог хочет, чтобы мы ему молились'],
  ),
  MemoryCard(
    id: '40_6_7-8-9-10-11-12-13',
    bookId: 40,
    chapter: 6,
    verses: <int>[7, 8, 9, 10, 11, 12, 13],
    topicIds: <MemoryTopicId>[MemoryTopicId.prayer],
    truthNumbers: <int>[15],
    truthSummaries: <String>['В Библии объясняется, как правильно молиться'],
  ),
  MemoryCard(
    id: '42_11_1-2-3-4',
    bookId: 42,
    chapter: 11,
    verses: <int>[1, 2, 3, 4],
    topicIds: <MemoryTopicId>[MemoryTopicId.prayer],
    truthNumbers: <int>[15],
    truthSummaries: <String>['В Библии объясняется, как правильно молиться'],
  ),
  MemoryCard(
    id: '40_7_7-8',
    bookId: 40,
    chapter: 7,
    verses: <int>[7, 8],
    topicIds: <MemoryTopicId>[MemoryTopicId.prayer],
    truthNumbers: <int>[16],
    truthSummaries: <String>['Молиться нужно как можно чаще'],
  ),
  MemoryCard(
    id: '52_5_17',
    bookId: 52,
    chapter: 5,
    verses: <int>[17],
    topicIds: <MemoryTopicId>[MemoryTopicId.prayer],
    truthNumbers: <int>[16],
    truthSummaries: <String>['Молиться нужно как можно чаще'],
  ),

  // --- ИИСУС ХРИСТОС ---
  MemoryCard(
    id: '40_6_14-15-34',
    bookId: 40,
    chapter: 6,
    verses: <int>[14, 15, 34],
    topicIds: <MemoryTopicId>[MemoryTopicId.jesus],
    truthNumbers: <int>[17],
    truthSummaries: <String>[
      'Иисус Христос — великий учитель, и его советы до сих пор актуальны',
    ],
  ),
  MemoryCard(
    id: '40_7_12',
    bookId: 40,
    chapter: 7,
    verses: <int>[12],
    topicIds: <MemoryTopicId>[MemoryTopicId.jesus],
    truthNumbers: <int>[17],
    truthSummaries: <String>[
      'Иисус Христос — великий учитель, и его советы до сих пор актуальны',
    ],
  ),
  MemoryCard(
    id: '40_24_3-7-8-14',
    bookId: 40,
    chapter: 24,
    verses: <int>[3, 7, 8, 14],
    topicIds: <MemoryTopicId>[MemoryTopicId.jesus],
    truthNumbers: <int>[18],
    truthSummaries: <String>[
      'Иисус Христос предсказал многое из того, что мы видим вокруг',
    ],
  ),
  MemoryCard(
    id: '40_16_16',
    bookId: 40,
    chapter: 16,
    verses: <int>[16],
    topicIds: <MemoryTopicId>[MemoryTopicId.jesus],
    truthNumbers: <int>[19],
    truthSummaries: <String>['Иисус Христос — Сын Бога'],
  ),
  MemoryCard(
    id: '43_3_16',
    bookId: 43,
    chapter: 3,
    verses: <int>[16],
    topicIds: <MemoryTopicId>[MemoryTopicId.jesus],
    truthNumbers: <int>[19],
    truthSummaries: <String>['Иисус Христос — Сын Бога'],
  ),
  MemoryCard(
    id: '62_4_15',
    bookId: 62,
    chapter: 4,
    verses: <int>[15],
    topicIds: <MemoryTopicId>[MemoryTopicId.jesus],
    truthNumbers: <int>[19],
    truthSummaries: <String>['Иисус Христос — Сын Бога'],
  ),
  MemoryCard(
    id: '43_14_28',
    bookId: 43,
    chapter: 14,
    verses: <int>[28],
    topicIds: <MemoryTopicId>[MemoryTopicId.jesus],
    truthNumbers: <int>[20],
    truthSummaries: <String>['Иисус Христос — не Бог'],
  ),
  MemoryCard(
    id: '46_11_3',
    bookId: 46,
    chapter: 11,
    verses: <int>[3],
    topicIds: <MemoryTopicId>[MemoryTopicId.jesus],
    truthNumbers: <int>[20],
    truthSummaries: <String>['Иисус Христос — не Бог'],
  ),

  // --- ЦАРСТВО БОГА ---
  MemoryCard(
    id: '27_2_44',
    bookId: 27,
    chapter: 2,
    verses: <int>[44],
    topicIds: <MemoryTopicId>[MemoryTopicId.kingdom],
    truthNumbers: <int>[21, 22],
    truthSummaries: <String>[
      'Царство Бога — это реальное правительство на небе',
      'На смену всем человеческим правительствам придёт Царство Бога',
    ],
  ),
  MemoryCard(
    id: '27_7_13-14',
    bookId: 27,
    chapter: 7,
    verses: <int>[13, 14],
    topicIds: <MemoryTopicId>[MemoryTopicId.kingdom],
    truthNumbers: <int>[21],
    truthSummaries: <String>[
      'Царство Бога — это реальное правительство на небе',
    ],
  ),
  MemoryCard(
    id: '40_6_9-10',
    bookId: 40,
    chapter: 6,
    verses: <int>[9, 10],
    topicIds: <MemoryTopicId>[MemoryTopicId.kingdom],
    truthNumbers: <int>[21],
    truthSummaries: <String>[
      'Царство Бога — это реальное правительство на небе',
    ],
  ),
  MemoryCard(
    id: '66_11_15',
    bookId: 66,
    chapter: 11,
    verses: <int>[15],
    topicIds: <MemoryTopicId>[MemoryTopicId.kingdom],
    truthNumbers: <int>[21],
    truthSummaries: <String>[
      'Царство Бога — это реальное правительство на небе',
    ],
  ),
  MemoryCard(
    id: '19_2_7-8-9',
    bookId: 19,
    chapter: 2,
    verses: <int>[7, 8, 9],
    topicIds: <MemoryTopicId>[MemoryTopicId.kingdom],
    truthNumbers: <int>[22],
    truthSummaries: <String>[
      'На смену всем человеческим правительствам придёт Царство Бога',
    ],
  ),
  MemoryCard(
    id: '19_37_10-11',
    bookId: 19,
    chapter: 37,
    verses: <int>[10, 11],
    topicIds: <MemoryTopicId>[MemoryTopicId.kingdom],
    truthNumbers: <int>[23],
    truthSummaries: <String>[
      'Только Царство Бога способно решить все проблемы человечества',
    ],
  ),
  MemoryCard(
    id: '19_46_9',
    bookId: 19,
    chapter: 46,
    verses: <int>[9],
    topicIds: <MemoryTopicId>[MemoryTopicId.kingdom],
    truthNumbers: <int>[23],
    truthSummaries: <String>[
      'Только Царство Бога способно решить все проблемы человечества',
    ],
  ),
  MemoryCard(
    id: '23_65_21-22-23',
    bookId: 23,
    chapter: 65,
    verses: <int>[21, 22, 23],
    topicIds: <MemoryTopicId>[MemoryTopicId.kingdom],
    truthNumbers: <int>[23],
    truthSummaries: <String>[
      'Только Царство Бога способно решить все проблемы человечества',
    ],
  ),

  // --- СТРАДАНИЯ ---
  MemoryCard(
    id: '5_32_4',
    bookId: 5,
    chapter: 32,
    verses: <int>[4],
    topicIds: <MemoryTopicId>[MemoryTopicId.suffering],
    truthNumbers: <int>[24],
    truthSummaries: <String>['Бог не виновен в наших страданиях'],
  ),
  MemoryCard(
    id: '59_1_13',
    bookId: 59,
    chapter: 1,
    verses: <int>[13],
    topicIds: <MemoryTopicId>[MemoryTopicId.suffering],
    truthNumbers: <int>[24],
    truthSummaries: <String>['Бог не виновен в наших страданиях'],
  ),
  MemoryCard(
    id: '42_4_5-6',
    bookId: 42,
    chapter: 4,
    verses: <int>[5, 6],
    topicIds: <MemoryTopicId>[MemoryTopicId.suffering],
    truthNumbers: <int>[25],
    truthSummaries: <String>['Миром правит Сатана'],
  ),
  MemoryCard(
    id: '62_5_19',
    bookId: 62,
    chapter: 5,
    verses: <int>[19],
    topicIds: <MemoryTopicId>[MemoryTopicId.suffering],
    truthNumbers: <int>[25],
    truthSummaries: <String>['Миром правит Сатана'],
  ),
  MemoryCard(
    id: '19_34_17-18-19',
    bookId: 19,
    chapter: 34,
    verses: <int>[17, 18, 19],
    topicIds: <MemoryTopicId>[MemoryTopicId.suffering],
    truthNumbers: <int>[26],
    truthSummaries: <String>[
      'Богу больно смотреть на наши страдания, и он хочет нам помочь',
    ],
  ),
  MemoryCard(
    id: '23_41_10-13',
    bookId: 23,
    chapter: 41,
    verses: <int>[10, 13],
    topicIds: <MemoryTopicId>[MemoryTopicId.suffering],
    truthNumbers: <int>[26],
    truthSummaries: <String>[
      'Богу больно смотреть на наши страдания, и он хочет нам помочь',
    ],
  ),
  MemoryCard(
    id: '23_65_17',
    bookId: 23,
    chapter: 65,
    verses: <int>[17],
    topicIds: <MemoryTopicId>[MemoryTopicId.suffering],
    truthNumbers: <int>[27],
    truthSummaries: <String>['Скоро Бог покончит со страданиями'],
  ),
  MemoryCard(
    id: '66_21_3-4',
    bookId: 66,
    chapter: 21,
    verses: <int>[3, 4],
    topicIds: <MemoryTopicId>[MemoryTopicId.suffering, MemoryTopicId.death],
    truthNumbers: <int>[27, 31],
    truthSummaries: <String>[
      'Скоро Бог покончит со страданиями',
      'Скоро «смерти больше не будет»',
    ],
  ),

  // --- СМЕРТЬ ---
  MemoryCard(
    id: '21_9_5',
    bookId: 21,
    chapter: 9,
    verses: <int>[5],
    topicIds: <MemoryTopicId>[MemoryTopicId.death],
    truthNumbers: <int>[28],
    truthSummaries: <String>[
      'Когда человек умирает, он перестаёт существовать; умершие не страдают',
    ],
  ),
  MemoryCard(
    id: '43_11_11-12-13-14',
    bookId: 43,
    chapter: 11,
    verses: <int>[11, 12, 13, 14],
    topicIds: <MemoryTopicId>[MemoryTopicId.death],
    truthNumbers: <int>[28],
    truthSummaries: <String>[
      'Когда человек умирает, он перестаёт существовать; умершие не страдают',
    ],
  ),
  MemoryCard(
    id: '19_146_4',
    bookId: 19,
    chapter: 146,
    verses: <int>[4],
    topicIds: <MemoryTopicId>[MemoryTopicId.death],
    truthNumbers: <int>[29],
    truthSummaries: <String>['Умершие не могут нам ни помочь, ни навредить'],
  ),
  MemoryCard(
    id: '21_9_6-10',
    bookId: 21,
    chapter: 9,
    verses: <int>[6, 10],
    topicIds: <MemoryTopicId>[MemoryTopicId.death],
    truthNumbers: <int>[29],
    truthSummaries: <String>['Умершие не могут нам ни помочь, ни навредить'],
  ),
  MemoryCard(
    id: '18_14_13-14-15',
    bookId: 18,
    chapter: 14,
    verses: <int>[13, 14, 15],
    topicIds: <MemoryTopicId>[MemoryTopicId.death],
    truthNumbers: <int>[30],
    truthSummaries: <String>[
      'Близкие люди, которых мы потеряли, вернутся к жизни',
    ],
  ),
  MemoryCard(
    id: '43_5_28-29',
    bookId: 43,
    chapter: 5,
    verses: <int>[28, 29],
    topicIds: <MemoryTopicId>[MemoryTopicId.death],
    truthNumbers: <int>[30],
    truthSummaries: <String>[
      'Близкие люди, которых мы потеряли, вернутся к жизни',
    ],
  ),
  MemoryCard(
    id: '44_24_15',
    bookId: 44,
    chapter: 24,
    verses: <int>[15],
    topicIds: <MemoryTopicId>[MemoryTopicId.death],
    truthNumbers: <int>[30],
    truthSummaries: <String>[
      'Близкие люди, которых мы потеряли, вернутся к жизни',
    ],
  ),
  MemoryCard(
    id: '23_25_8',
    bookId: 23,
    chapter: 25,
    verses: <int>[8],
    topicIds: <MemoryTopicId>[MemoryTopicId.death],
    truthNumbers: <int>[31],
    truthSummaries: <String>['Скоро «смерти больше не будет»'],
  ),

  // --- РЕЛИГИЯ ---
  MemoryCard(
    id: '24_7_11',
    bookId: 24,
    chapter: 7,
    verses: <int>[11],
    topicIds: <MemoryTopicId>[MemoryTopicId.religion],
    truthNumbers: <int>[32],
    truthSummaries: <String>['Бог одобряет не все религии'],
  ),
  MemoryCard(
    id: '40_7_13-14-21-22-23',
    bookId: 40,
    chapter: 7,
    verses: <int>[13, 14, 21, 22, 23],
    topicIds: <MemoryTopicId>[MemoryTopicId.religion],
    truthNumbers: <int>[32],
    truthSummaries: <String>['Бог одобряет не все религии'],
  ),
  MemoryCard(
    id: '23_29_13',
    bookId: 23,
    chapter: 29,
    verses: <int>[13],
    topicIds: <MemoryTopicId>[MemoryTopicId.religion],
    truthNumbers: <int>[33],
    truthSummaries: <String>['Бог ненавидит лицемерие'],
  ),
  MemoryCard(
    id: '33_3_11',
    bookId: 33,
    chapter: 3,
    verses: <int>[11],
    topicIds: <MemoryTopicId>[MemoryTopicId.religion],
    truthNumbers: <int>[33],
    truthSummaries: <String>['Бог ненавидит лицемерие'],
  ),
  MemoryCard(
    id: '41_7_6-7-8',
    bookId: 41,
    chapter: 7,
    verses: <int>[6, 7, 8],
    topicIds: <MemoryTopicId>[MemoryTopicId.religion],
    truthNumbers: <int>[33],
    truthSummaries: <String>['Бог ненавидит лицемерие'],
  ),
  MemoryCard(
    id: '33_4_3',
    bookId: 33,
    chapter: 4,
    verses: <int>[3],
    topicIds: <MemoryTopicId>[MemoryTopicId.religion],
    truthNumbers: <int>[34],
    truthSummaries: <String>[
      'Отличительная черта истинной религии — это любовь',
    ],
  ),
  MemoryCard(
    id: '43_13_34-35',
    bookId: 43,
    chapter: 13,
    verses: <int>[34, 35],
    topicIds: <MemoryTopicId>[MemoryTopicId.religion],
    truthNumbers: <int>[34],
    truthSummaries: <String>[
      'Отличительная черта истинной религии — это любовь',
    ],
  ),
];

/// Returns the [MemoryTopic] matching [id].
MemoryTopic memoryTopicById(MemoryTopicId id) {
  return memoryTopics.firstWhere((topic) => topic.id == id);
}

/// Returns all cards belonging to [topicId], or all cards when `null`.
List<MemoryCard> memoryCardsForTopic(MemoryTopicId? topicId) {
  if (topicId == null) {
    return List<MemoryCard>.unmodifiable(memorizationCards);
  }
  return memorizationCards
      .where((card) => card.topicIds.contains(topicId))
      .toList(growable: false);
}

/// Returns all cards supporting Appendix A truth #[truthNumber].
List<MemoryCard> memoryCardsForTruth(int truthNumber) {
  return memorizationCards
      .where((card) => card.truthNumbers.contains(truthNumber))
      .toList(growable: false);
}
