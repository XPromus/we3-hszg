#import "../../../Template/hszg.typ": *

== Schichten

#slide(align: horizon)[

  #speaker-note()[
    Jede Schicht kennt nur die darunterliegende: Repositories wissen nichts von SQL, Hibernate nichts von Spring. Genau diese Entkopplung macht es möglich, PostgreSQL gegen H2 zu tauschen, ohne eine Zeile am Repository-Code zu ändern. Im Modulverzeichnis funktioniert dieser Stack auch umgekehrt als Prüfungsfrage: Nennt die fünf Schichten von oben nach unten.
  ]

  #set text(size: 20pt)
  #let nodeWidth = 30em
  #fletcher-diagram(
    node-stroke: hszg-green + 3pt,
    node-fill: background,
    node-inset: 15pt,
    node-corner-radius: 0pt,
    spacing: (10mm, 5mm),

    edge((-1, 0), "-|>", (-1, 5), stroke: hszg-green + 3pt),

    fletcher.node((0, 0), [Custom Repositories, Services], width: nodeWidth),
    pause,
    fletcher.node((0, 1), [Spring Data JPA \ #text(size: 18pt)[_Repository Interfaces, Derived Queries_]], width: nodeWidth),
    pause,
    fletcher.node((0, 2), [Jakarta Persistance (JPA), JPQL, ...], width: nodeWidth),
    pause,
    fletcher.node((0, 3), [Hibernate ORM \ #text(size: 18pt)[_SQL Generation, Dirty Checking, Caching_]], width: nodeWidth),
    pause,
    fletcher.node((0, 4), [JDBC Driver], width: nodeWidth),
    pause,
    fletcher.node((0, 5), [Datenbank], width: nodeWidth),
  )
]

#slide(align: horizon)[

  #speaker-note()[
    Historischer Kontext: JDBC gibt es seit 1997, Hibernate seit 2001, gegründet von Gavin King explizit als Reaktion auf den umständlichen EJB-2-Standard. Zum Vendor Lock: Sobald Hibernate-spezifische Annotationen oder APIs im Code stehen, wird ein Wechsel zu einem anderen Provider wie EclipseLink teuer. Prüfungsrelevant: Wer ist Default-Provider in Spring Boot? (Antwort: Hibernate.)
  ]

  *JDBC (Die Baseline):*
  - Roher Datenbankzugang über Java
  - Der Entwickler verwaltet Verbindungen, schreibt SQL und mapped `ResultSet` manuell auf Felder
  - Es funktioniert, ist aber verbose und zieht SQL in den Business-Code

  #pause

  *Hibernate (Der Provider):*
  - Hibernate ist der praktische Standard für JPA Implementierungen und der Standard in Spring Boot
  - Übersetzt Entity-State zu SQL und setzt Dirty Checking, Caching und Lazy-Loading um
  - Hibernate bringt auch extra Features mit $arrow$ Bei Nutzung Vendor lock
]

#slide(align: horizon)[

  #speaker-note()[
    JPA hieß früher Java Persistence API und wurde von Oracle an Eclipse übergeben, seit Jakarta EE 9 heißt das Paket jakarta.persistence statt javax.persistence. Bei Altcode sieht man oft noch die alten Imports. Wichtig fürs Verständnis: Der Code in diesem Kurs hängt an JPA und Spring Data, nie direkt an Hibernate. Der JDK Proxy bedeutet konkret: Es gibt nie eine von euch geschriebene Repository-Klasse, die Implementierung entsteht zur Laufzeit.
  ]

  #set text(size: 20pt)
  *Jakarta Persistence (Die Spezifikation):*
  - JPA ist _nur_ eine Spezifikation: Eine Menge an Interfaces und Annotationen, die durch JakartaEE definiert werden
  - Spec definiert, was ein ORM tun muss, aber enthält keine Implementation
  - Code ist nur von diesen APIs abhängig
  - Provider kann theoretisch einfach gewechselt werden
  
  #pause

  *Spring Data JPA (Die Abstraktion):*
  - Spring Data JPA ist die höchste Schicht und entfernt den restlichen Boilerplate
  - Früher: Schreiben von DAO-Implementationen mit `EntityManager`
  - Spring Data generiert sie zur Runtime
  - Entwickler deklariert nur ein Interface
  - Spring Data JPA erstellt einen dynamischen JDK Proxy, unterstützt durch `SimpleJpaRepository` und _derived-query Execution_
  - Spring Data Konzept ist Provider-agnostisch: `spring-data-mongodb`, `spring-data-jdbc` nutzen das gleiche Repository-Modell
]

== Interface Hierarchie

#slide(align: horizon)[
  JPA hat eine Interface Hierarchie, die Methoden pro Level hinzufügt
  - `Repository<T, ID>`: Marker Interface mit keinen Methoden. Wird genutzt für Spring Proxy Detection
  - `CrudRepository<T, ID>`: einfaches CRUD: `save`, `findById`, `findAll`, `count`, `existsById`, `delete`... (seit Boot 3 auch `ListCrudRepository` welches bei `findAll()` `List<T>` zurückgibt)
  - `PagingAndSortingRepository`: fügt `findAll(Pageable)` und `findAll(Sort)` hinzu
  - `JpaRepository<T, ID>`: JPA-spezifische Extras (`flush`, `saveAndFlush`, `deleteAllInBatch`, `getReferenceById`)

  Wenn `JpaRepository` genutzt wird, stehen sofort ~20 Methoden zur Verfügung, ohne eine Zeile SQL zu schreiben.
]

== Methoden

#slide(align: horizon)[
  #set text(size: 18pt)
  #table(
    columns: (auto, 1fr, 1fr),
    table.header(
      [Methode], [Was macht sie?], [Hinweise],
    ),
    [`save(entity)`], [Neu $arrow$ `persist()` \ Vorhanden $arrow$ `merge()`], [SQL kommt erst später in der Ausführung.],
    [`findById(id)`], [`SELECT` nach PK, returns `Optional<T>`], [In Kotlin eher `findByIdOrNull()` oder `orElse(null)`],
    [`findAll()`], [`SELECT` auf allen Rows], [Keine Limits, kann in Production gefährlich sein],
    [`count()` \ `existsById()`], [`COUNT` Query ohne Hydration], [Besser als `findAll().size > 0`],
    [`delete(entity)` \ `deleteById(id)`], [`SELECT` + `DELETE`, eine Entity pro SQL], [`deleteAll()` looped pro Row; `deleteAllInBatch()` löscht mit einem Statement],
    [`findAll(pageable)`], [`SELECT` mit Limit und Count Query], [Sorting mit `Sort.by("dueDate").descending()` wird in SQL ausgeführt],
  )
]

#slide(align: horizon)[
  *Transactions sind mit dabei:*
  - `SimpleJpaRepository` ist annotated
    - Reads laufen in einer read-only Transaction
    - Writes mit einer normalen Transaction
    - Einfache Repo-Aufrufe funktionieren auch ohne `@Transactional` Annotation

  *Derived Queries:*
  - Alles was über CRUD hinausgeht (z.B.: `findByTitleContainsIgnoreCase`) funktioniert
  - Spring Data übersetzt Funktionsnamen in ein JPA Criteria
  - JPA Criteria wird von Hibernate in SQL gerendert
  - Pipeline: Methodenname $arrow$ Criteria $arrow$ JPQL $arrow$ SQL 
]

== `save` in Detail

#slide(align: horizon)[
  #set text(size: 19pt)
  - Ist die Entity neu (keine ID oder ID ist null) ruft Spring Data `EntityManager.persist()` auf
  - Die Entity wird gemanaged und erhält eine neue ID
  #line(length: 100%, stroke: gray.lighten(50%))
  #pause
  - Wenn die Entity eine ID hat, geht Spring Data davon aus, dass sie existiert und ruft `merge()` auf
  - Hibernate erzeugt ein `SELECT` um die Entity zu laden und kopiert die neuen Daten in die Entity
  -  Jetzt existieren zwei Objekte
    1. Der Input mit den neuen Daten
    2. Die managed Instanz
  - `save()` gibt die managed Instanz zurück 
  #line(length: 100%, stroke: gray.lighten(50%))
  #pause
  *Edge Case:* Entities mit manuell zugewiesener ID brechen die `has ID = exists` Annahme. \
  *Fix:* Implementiere das `Persistable` Interface so, dass Spring Data nachfragt, ob eine Entity neu oder vorhanden ist. Oder `@Version` benutzen (null `@Version` ist ein guter Neu-Indikator)
]
