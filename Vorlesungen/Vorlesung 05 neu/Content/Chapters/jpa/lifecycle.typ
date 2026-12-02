#import "../../../Template/hszg.typ": *

== Lebenszyklus

#slide()[
  #grid(
    columns: (auto, 1fr),
    inset: 5pt,
    [
      #mermaid(read("../../../Images/lifecycle.mmd"))
    ], [
      #set text(size: 21pt)
      Es gibt *4 States*, die eine Entity besitzen kann

      - *Neu/Transient:* ein normales Object. Hibernate weiß nichts davon und es hat keine ID
      #pause
      - *Managed:* Eingebunden in einem offenen Persistence-Kontext
        - Der einzige State, bei dem Hibernate das Objekt observiert
        - Eine Row in der DB für die Entity
        - Änderungen werden übernommen 
      #pause
      - *Detached:* Wurde mal gemanaged, aber der Persistence-Kontext ist weg. Änderungen sind nicht sichtbar für Hibernate
      #pause
      - *Removed:* Vorgemerkt für den Löschvorgang. `DELETE` wird bei flush/commit ausgeführt
    ]
  )
]

#slide(align: horizon)[
  #set text(size: 21pt)
  ```kotlin
    val a = em.find(Todo::class.java, 1L) // SELECT issued
    val b = em.find(Todo::class.java, 1L) // kein SQL! Cache
    assert(a === b) // true, gleiches Objekt mit gleicher Referenz
  ```

  - Der Persistence Kontext ist eine Map (entity class, ID) $arrow$ Instance und funktioniert als der *first-level cache*: Mehrere Leseanfragen in einer Transaktion sind kostenlos
  - *Identity vs equality:* `a === b` ist Object identity
    - Nur garantiert im gleichen Kontext
    - Eine zweite Transaktion lädt eine andere Instanz $arrow$ Vergleiche müssen mit `equals()` oder `hashCode()` stattfinden und ID-basiert sein
]

#slide(align: horizon)[
  #set text(size: 21pt)
  ```kotlin
    @Transactional
    fun renameTodo(id: Long, title: String) {
      val todo = repo.findByIdOrNull(id) ?: throw NotFoundException()
      todo.title = title
      return
    }
  ```
  *Mechanismus:*
  - Wenn eine Entity _managed_ wird, speichert Hibernate einen internen Snapshot
  - Beim Flush wird der aktuelle State mit dem Snapshot verglichen
  - Geänderte Properties werden zu einem generierten `UPDATE` $arrow$ *Dirty Checking*

  *Konsequenzen:*
  - `save()` für eine managed Entity aufzurufen ist redundant
  - Nur managed und getrackte Felder werden verglichen $arrow$ Entities brauchen Veränderbarkeit
]

#slide(align: horizon)[
  #set text(size: 22pt)
  === Flush: Wann wird SQL ausgeführt?
  Flush: Der Moment, in dem Hibernate die States vergleicht und SQL aufruft. 
  Drei Auslöser:
  1. *Commit* einer Transaktion (immer)
  2. Vor JPQL/HQL Query, deren Ergebnisse ausstehende Änderungen beeinflussen könnten
  3. Manuell: `repo.saveAndFlush()` oder `em.flush()`

  #table(
    columns: (auto, 1fr, 1fr),
    table.header(
      [Konzept], [Was ist es?], [Häufige Fehler],
    ),
    [Flush], [State $arrow$ SQL bleibt innerhalb der Transaktion], [Kein Commit. Rollback macht geflushtes SQL rückgängig],
    [Commit], [Transaktion wird beendet], [Nichts mit `save()` zu tun],
    [`save()`], [Entity wird managed], [Kein sofortiger `INSERT`],
  )
]

#slide(align: horizon)[
  === `save()` vs. `merge()`
  - `persist(entity)`: Nur gültig für neue Entities
    - Das gleiche Objekt wird managed
    - Generierte ID wird eingefügt (Deshalb ist ID nullable)
  - `merge(detached)`: Gültig für existierende Entities
    - Hibernate lädt eine managed Kopie (ein `SELECT`)
    - Der Nutzer-State wird in die Kopie geschrieben und die managed Kopie wird zurückgegeben
    - Zwei Objekte existieren: 
      - Detached Input (unmanaged und ohne ID)
      - Fertige Instanz mit Änderungen
  
  *Spring Auswahlverfahren*
  - ID ist null oder `@Version` ist null $arrow$ `persist()`
  - Andernfalls $arrow$ `merge()` (zuerst ein `SELECT` und dann vielleicht ein `UPDATE`)
]

#slide(align: horizon)[
  === Der removed State
  `repo.delete(x)` setzt voraus, dass `x` geladen und managed ist. Danach wechselt es zu *removed*. 
  Das `DELETE` geht raus beim Flush/Commit. 
  Zwei Konsequenzen:
  - Nicht geladene Entity löschen: `deleteById(id)` führt zuerst ein `SELECT` aus um die Entity zu erhalten
  - `save(x)` für eine entfernte Entity verhält sich wie ein Merge und fügt die Entity wieder ein
]
