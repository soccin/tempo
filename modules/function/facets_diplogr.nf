// Manual FACETS dipLogR overrides
//
// params.facetsDipLogR is the path to a CSV with the header
// TUMOR_ID,NORMAL_ID,DIPLOGR. Pairs listed there are refit by
// DoFacetsRefit with the given dipLogR instead of using the DoFacets fit.
//
// Returns a map from "TUMOR__NORMAL" (String) to the dipLogR (String).
// The map is empty when params.facetsDipLogR is not set.

def facetsDipLogRMap() {
  if (!params.facetsDipLogR) {
    return [:]
  }

  def csvFile = file(params.facetsDipLogR, checkIfExists: true)
  def rows = csvFile.splitCsv(header: true)
  def dipLogRMap = [:]

  rows.each { row ->
    def idTumor = row.TUMOR_ID?.trim()
    def idNormal = row.NORMAL_ID?.trim()
    def dipLogR = row.DIPLOGR?.trim()

    if (!idTumor || !idNormal || !dipLogR) {
      error "facetsDipLogR: ${csvFile} needs columns TUMOR_ID,NORMAL_ID,DIPLOGR with no empty values; bad row: ${row}"
    }
    if (!dipLogR.isDouble()) {
      error "facetsDipLogR: DIPLOGR is not a number for ${idTumor}__${idNormal}: ${dipLogR}"
    }

    def pairId = "${idTumor}__${idNormal}".toString()
    if (dipLogRMap.containsKey(pairId)) {
      error "facetsDipLogR: pair ${pairId} is listed more than once in ${csvFile}"
    }
    dipLogRMap[pairId] = dipLogR
  }

  return dipLogRMap
}

// True if the pair is listed in the dipLogR map
def isFacetsRefit(dipLogRMap, idTumor, idNormal) {
  return dipLogRMap.containsKey("${idTumor}__${idNormal}".toString())
}

// The DoFacets fit for unlisted pairs plus the DoFacetsRefit fit for
// listed pairs. Both channels must start with idTumor, idNormal.
def facetsUseFit(dipLogRMap, defaultFit, refit) {
  return defaultFit
    .filter{ !isFacetsRefit(dipLogRMap, it[0], it[1]) }
    .mix(refit)
}
