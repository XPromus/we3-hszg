#import "Template/hszg.typ": *

#show: hszg-theme.with(
  config-info(
    title: [Spring Data JPA],
    subsubtitle: [Vorlesung 05],
    course: [Web Engineering 3],
    coursenumber: [204400],
    author: [M.Sc. Christopher-Manuel Hilgner],
    date: datetime(day: 04, month: 12, year: 2026),
    institution: [Hochschule Zittau/Görlitz],
    contact: [christopher.hilgner\@stud.hszg.de]
  ),
)

#set text(lang: "de")

#title-slide()
#include "Content/content.typ"
