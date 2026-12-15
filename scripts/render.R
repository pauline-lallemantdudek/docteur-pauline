# Rendu du site bilingue puis ajout des balises hreflang et du sitemap.
# Usage, depuis la racine du projet :  Rscript scripts/render.R
# Prérequis (une fois) : install.packages("babelquarto", repos = c("https://ropensci.r-universe.dev", "https://cloud.r-project.org"))

site_url <- "https://docteur-pauline.fr"
babelquarto::render_website(site_url = site_url)

site <- "_site"

# Le rendu de la version française produit aussi les sources *.en.qmd en pages
# *.en.html à la racine (doublons des pages de _site/en) : on les supprime,
# et on les retire de l'index de recherche.
stray <- list.files(site, pattern = "\\.en\\.html$", recursive = TRUE)
stray <- stray[!grepl("^(en|site_libs)/", stray)]
unlink(file.path(site, stray))
search_file <- file.path(site, "search.json")
if (length(stray) && file.exists(search_file)) {
  search <- jsonlite::read_json(search_file)
  keep <- vapply(search, function(x) !(sub("#.*$", "", x$href) %in% stray), logical(1))
  jsonlite::write_json(search[keep], search_file, auto_unbox = TRUE, null = "null")
}

# babelquarto place le sélecteur de langue au début du menu de gauche (sans option
# pour le déplacer) : on le met en tête du menu de droite, à gauche de l'icône enveloppe.
for (f in list.files(site, pattern = "\\.html$", recursive = TRUE, full.names = TRUE)) {
  if (!any(grepl("languages-links-parent", readLines(f, warn = FALSE), fixed = TRUE))) next
  doc <- xml2::read_html(f)
  li <- xml2::xml_parent(xml2::xml_find_first(doc, "//div[@id='languages-links-parent']"))
  right <- xml2::xml_find_first(doc, "//ul[contains(@class, 'navbar-nav') and contains(@class, 'ms-auto')]")
  if (inherits(right, "xml_missing")) next
  xml2::xml_set_attr(li, "class", "nav-item babelquarto-languages-item")
  # Menu déroulant aligné à droite du bouton, pour ne pas déborder de l'écran.
  menu <- xml2::xml_find_first(li, ".//ul[@id='languages-links']")
  xml2::xml_set_attr(menu, "class", "dropdown-menu dropdown-menu-end")
  xml2::xml_add_child(right, li, .where = 0)
  xml2::xml_remove(li)
  xml2::write_html(doc, f)
}

langs <- c(fr = "", en = "en/")

pages_fr <- list.files(site, pattern = "\\.html$", recursive = TRUE)
pages_fr <- pages_fr[!grepl("^(en|site_libs)/", pages_fr)]
# Seules les pages qui ont une source traduite (*.en.qmd) sont reliées ;
# les cours restés en français ne reçoivent pas de balise hreflang="en".
en_src <- list.files(".", pattern = "\\.en\\.qmd$", recursive = TRUE)
en_src <- en_src[!grepl("^(_site|en)/", en_src)]
pairs  <- intersect(sub("\\.en\\.qmd$", ".html", sub("^\\./", "", en_src)), pages_fr)

url_of <- function(lang, page) {
  page <- sub("(^|/)index\\.html$", "\\1", page)
  paste0(site_url, "/", langs[[lang]], page)
}

# babelquarto ajoute ses propres balises hreflang partout, y compris sur les cours
# restés en français (vers des pages *.en.html inexistantes) : on les retire.
for (f in file.path(site, setdiff(pages_fr, pairs))) {
  html <- readLines(f, warn = FALSE, encoding = "UTF-8")
  drop <- grepl('rel="alternate" hreflang=', html, fixed = TRUE)
  if (any(drop)) writeLines(html[!drop], f, useBytes = TRUE)
}

for (page in pairs) {
  tags <- c(
    sprintf('<link rel="alternate" hreflang="fr" href="%s">', url_of("fr", page)),
    sprintf('<link rel="alternate" hreflang="en" href="%s">', url_of("en", page)),
    sprintf('<link rel="alternate" hreflang="x-default" href="%s">', url_of("fr", page))
  )
  for (f in file.path(site, c(page, file.path("en", page)))) {
    html <- readLines(f, warn = FALSE, encoding = "UTF-8")
    html <- html[!grepl('rel="alternate" hreflang=', html, fixed = TRUE)]
    i <- grep("</head>", html, fixed = TRUE)[1]
    html <- append(html, tags, after = i - 1)
    writeLines(html, f, useBytes = TRUE)
  }
}

# Sitemap unique pour les deux langues, avec les alternates.
entries <- vapply(pages_fr, function(page) {
  alt <- if (page %in% pairs) paste0(
    sprintf('\n    <xhtml:link rel="alternate" hreflang="fr" href="%s"/>', url_of("fr", page)),
    sprintf('\n    <xhtml:link rel="alternate" hreflang="en" href="%s"/>', url_of("en", page))
  ) else ""
  one <- sprintf("  <url>\n    <loc>%s</loc>%s\n  </url>", url_of("fr", page), alt)
  if (page %in% pairs) one <- paste0(one, "\n",
    sprintf("  <url>\n    <loc>%s</loc>%s\n  </url>", url_of("en", page), alt))
  one
}, character(1))
writeLines(c('<?xml version="1.0" encoding="UTF-8"?>',
  '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:xhtml="http://www.w3.org/1999/xhtml">',
  entries, "</urlset>"), file.path(site, "sitemap.xml"), useBytes = TRUE)

message(length(pairs), " pages bilingues reliées par hreflang.")
