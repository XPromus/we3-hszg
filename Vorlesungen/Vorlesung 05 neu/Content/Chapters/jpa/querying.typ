#import "../../../Template/hszg.typ": *

= Querying

== Recap

#slide(align: horizon)[
  *Wie funktionieren Queries?*
  - Repository-Methode wird vom Entwickler implementiert
  - Spring Data parst den Methodennamen beim Startup und baut damit JPA-Kriterien auf
  - Hibernate rendert SQL basierend auf Kriterien

  #pause

  *Wenn Namen unlesbar werden:*
  Zwei bis drei Parameter pro Name sind machbar. Ab einem vierten `And` sollte man zu `@Query` wechseln.

  #pause

  #text(size: 17pt)[
    `findTodosByOwnerAndTitleContainingIgnoreCaseAndDueDateBetweenAndDoneOrderByDueDateDesc`
  ]
  
  #pause

  ist ok ... aber will man das?

  #v(1fr)
  *Beispiel zur Pipeline $arrow$*
  #v(1fr)
]

== Beispiel

#slide(align: horizon)[
  ```kotlin
    class Todo(
      var id: Long? = null,
      var title: String = "",
      var done: Boolean = false,
      var dueDate: LocalDate? = null,
    )

    interface TodoRepository : JpaRepository<Todo, Long> {
      fun findByTitleContainingIgnoreCaseAndDone(
        title: String,
        done: Boolean,
      ): List<Todo>
    }
  ```
]

#slide()[
  === Schritt 1: Startup - Spring Data parsed Methodenname
  Beim Anwendungsstart baut Spring Data eine `JpaRepositoryFactory` für das Interface, findet keine Implementation und entscheidet sich, eine eigene abzuleiten:
  #pause
  1. `PartTree` teilt den Namen:
    - Subjekt: `findBy`
    - Prädikate: `Title`, `Containing`, `IgnoreCase`, `And`, `Done`
  #pause
  2. Jeder Teil wird auf einen `Part` gemapped (mit `LIKE` und `IGNORE_CASE` und Metadata Property Lookup)
    - `title` & `done` werden mit `Todo` gefunden
    - Rechtschreibfehler werfen #text(size: 20pt)[`PropertyReferenceException: No property 'titel' found for type 'Todo'`]
  #pause
  3. Der parsed Tree wird gespeichert $arrow$ Parameter werden zur Runtime eingefügt
]

#slide(align: horizon)[
  #set text(18pt)
  #figure(
    fletcher.diagram(
      node-stroke: hszg-green + 3pt,
      node-inset: 15pt,
      node-fill: background,
      node-corner-radius: 0pt,
      node-shape: rect,
      edge-stroke: hszg-green + 2pt,
      fletcher.node((0, 0), [
        PartTree \ 
        `findByTitleContainingIgnoreCaseAndDone`
        ], name: <title>),
      fletcher.node((-0.5, 1), [
        Subject `findBy` \
        `type = FIND` \
        `distinct = false` \
        `limit = none`
      ], name: <subject>),
      fletcher.node((0.5, 1), [
        Predicate \
        `operator = AND`
      ], name: <predicate>),
      fletcher.node((0, 2), [
        Teil 1 \
        `property = 'title'` \
        `type = LIKE` \
        `(CONTAINING)` \
        `ignoreCase = true` \
        `param #0 → title: String` \
      ], name: <part_1>),
      fletcher.node((1, 2), [
        Teil 2 \
        `property = 'done'` \
        `type = SIMPLE_PROPERTY` \
        `ignoreCase = false` \
        `param #1 → done: Boolean`
      ], name: <part_2>),
      edge(<title>, "-|>", <subject>),
      edge(<title>, "-|>", <predicate>),
      edge(<predicate>, "-|>", <part_1>),
      edge(<predicate>, "-|>", <part_2>),
    )
  )
  #speaker-note()[
    - *Subject:* Alles vor dem ersten `By`. Legt die Art der Query fest (`exists` $arrow$ `SELECT` oder `delete` $arrow$ `DELETE`)
    - *Predicate:* Alles nach `By`. Werden zuerst durch `Or` geteilt und danach in jeder Or-Gruppe nach `And`. Derived Methoden können nicht `A AND (B OR C)` darstellen $arrow$ `(A AND B) OR C` würde entstehen
    - *Part:* Ein Property Pfad mit Keywords. Keywords werden gefunden durch abgleichen des längesten bekannten Suffix (`ContainingIgnoreCase` = `CONTAINING` + `IGNORE_CASE`). Alles danach ist der Property Name. Nested Properties können so dargestellt werden: `findByOwner_Name()` $arrow$ `owner.name`
  ]
]

#slide()[
  === Schritt 2: Aufbau der Criteria-Query durch JPA
  #set text(size: 20pt)
  ```java
    CriteriaBuilder cb = em.getCriteriaBuilder();
    CriteriaQuery<Todo> cq = cb.createQuery(Todo.class);
    Root<Todo> root = cq.from(Todo.class);

    Predicate titleLike = cb.like(
      cb.lower(root.get("title")),
      cb.lower(cb.parameter(String.class, "title"))
    );
    Predicate doneEq = cb.equal(
      root.get("done"), 
      cb.parameter(Boolean.class, "done")
    );

    cq.select(root).where(cb.and(titleLike, doneEq));
  ```
]

#slide()[
  === Schritt 3: JPQL
  Hibernate übersetzt den Criteria-Tree zu JPQL Semantiken $arrow$ die gleiche Query wie handgeschrieben
  #set text(size: 20pt)
  ```kotlin
    @Query(
      """
        SELECT t FROM Todo t
        WHERE LOWER(t.title) LIKE LOWER(CONCAT('%', :title, '%'))
        AND t.done = :done
      """
    )
    fun search(
      @Param("title") title: String, 
      @Param("done") done: Boolean
    ): List<Todo>
  ```
]

#slide()[
  === Schritt 4: Hibernate rendert SQL
  Hibernate übersetzt JPQL zu SQL mit dem aktiven Dialekt (PostgreSQL, H2, ...)

  ```sql
    select
      t1_0.id,
      t1_0.done,
      t1_0.due_date,
      t1_0.title
    from todo t1_0
    where lower(t1_0.title) like lower(concat('%', ?, ?)) escape ''
      and t1_0.done = ?
  ```
]

== `@Query`: JPQL, native SQL

#slide(align: horizon)[
  #table(
    columns: (auto, 1fr, 1fr),
    table.header(
      [], [JPQL], [nativeQuery = true],
    ),
    [Queries gegen], [Entities und Property Names], [Tables und Columns],
    [Datenbank Dialekt], [Portabel zwischen DBs], [ein Dialekt festgelegt],
    [Return Values], [Entities, DTOs, Scalars], [Entities (mapped), Scalars, DTOs (schwerer)],
    [Gebraucht für], [95% der Fälle], [Window-Funktionen, CTEs, Edge Cases],
  )
]

#slide(align: horizon)[
  #set text(size: 19pt)
  ```kotlin
    interface TodoRepository : JpaRepository<Todo, Long> {
      @Query("SELECT t FROM Todo t WHERE LOWER(t.title) LIKE LOWER(CONCAT('%', :q, '%')) AND t.done = false")
      fun searchOpen(@Param("q") q: String, pageable: Pageable): Page<Todo>

      @Query(
        nativeQuery = true, 
        value = "SELECT t.* FROM todo t JOIN tag_todo g ON g.todo_id = t.id WHERE g.tag = :tag", 
        countQuery = "SELECT count(*) FROM todo t JOIN tag_todo g ON g.todo_id = t.id WHERE g.tag = :tag"
      )
      fun byTagNative(@Param("tag") tag: String, pageable: Pageable): Page<Todo>
    }
  ```

  - *Named Parameters:* `:param` wird gegenüber `?1` bevorzugt
  - Native + `Pageable` benötigt `countQuery`, da Spring die Count-Query nicht zuverlässig erraten kann
]

== Projections

#slide(align: horizon)[
  *Grundregel:* Man sollte keine vollen Entities schicken
  - Entities ziehen Lazy Relations mit in die Response
  - DB Schema sollte nicht der API Contract sein

  *Interface Projection:* Spring generiert einen Proxy, der nur die angegebenen Properties zurückgibt.
  ```kotlin
    interface TodoOverview {
      val id: Long,
      val title: String
    }

    fun findAllProjectedBy(pageable: Pageable): Page<TodoOverview>
  ```
]

#slide(align: horizon)[
  *DTO Constructor Projection:* Bester Ansatz für Kotlin. Kein Proxy oder Reflexions-Tricks
  ```kotlin
    data class TodoSummary(val id: Long, val title: String, val count: Long)

    @Query("""
      SELECT new com.example.todos.dto.TodoSummary(t.id, t.title, count(i.id))
      FROM Todo t LEFT JOIN t.items i
      GROUP BY t.id, t.title
    """)
    fun summarize(pageable: Pageable): Page<TodoSummary>
  ```
]

// == Pagination und Sorting

// #slide(align: horizon)[
//   ```kotlin
//     val page: Page<Todo> = repo.findAll(
//       PageRequest.of(0, 20, Sort.by("dueDate").descending().and(Sort.by("id")))
//     )
//   ```

//   #table(
//     columns: (auto, auto, auto, 1fr),
//     table.header(
//       [Return], [Count query?], [], [],
//     )
//   )
// ]
