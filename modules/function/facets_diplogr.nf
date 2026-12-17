// Per-pair FACETS settings, each from a CSV named by a parameter:
//   params.facetsDipLogR    pairs refit with a manual dipLogR
//   params.facetsUnmatched  pairs whose normal is from another person
//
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

// Pairs whose normal is not from the same person
//
// params.facetsUnmatched is the path to a CSV with the header
// TUMOR_ID,NORMAL_ID,HET_THRESH. For pairs listed there FACETS calls
// heterozygous SNPs from the tumor (facets unmatched mode): a SNP is het
// if its tumor allele fraction is between HET_THRESH and 1 - HET_THRESH
// and its tumor depth is at least 50. The depth limit is fixed in
// facets::procSnps.
//
// HET_THRESH must be above 0 and below 0.5, and not 0.25. facets replaces
// 0.25 by 0.10 in this mode without a message, so the fit would not use
// the value in the CSV. The default of facets in this mode is 0.10. A
// lower value keeps more SNPs of LOH regions in a pure tumor: at purity
// p the minor allele fraction in LOH is (1-p)/2 with two copies and
// (1-p)/(2-p) with one copy, and a SNP under the threshold is not used.
//
// Returns a map from "TUMOR__NORMAL" (String) to HET_THRESH (String).
// The map is empty when params.facetsUnmatched is not set.

def facetsUnmatchedMap() {
  if (!params.facetsUnmatched) {
    return [:]
  }

  def csvFile = file(params.facetsUnmatched, checkIfExists: true)
  def rows = csvFile.splitCsv(header: true)
  def unmatchedMap = [:]

  rows.each { row ->
    def idTumor = row.TUMOR_ID?.trim()
    def idNormal = row.NORMAL_ID?.trim()
    def hetThresh = row.HET_THRESH?.trim()

    if (!idTumor || !idNormal || !hetThresh) {
      error "facetsUnmatched: ${csvFile} needs columns TUMOR_ID,NORMAL_ID,HET_THRESH with no empty values; bad row: ${row}"
    }
    if (!hetThresh.isDouble() || hetThresh.toDouble() <= 0 || hetThresh.toDouble() >= 0.5) {
      error "facetsUnmatched: HET_THRESH must be a number above 0 and below 0.5 for ${idTumor}__${idNormal}: ${hetThresh}"
    }
    // facets replaces 0.25 by 0.10 in unmatched mode without a message
    if (hetThresh.toDouble() == 0.25) {
      error "facetsUnmatched: HET_THRESH 0.25 is replaced by 0.10 inside facets; give 0.10 or another value for ${idTumor}__${idNormal}"
    }

    def pairId = "${idTumor}__${idNormal}".toString()
    if (unmatchedMap.containsKey(pairId)) {
      error "facetsUnmatched: pair ${pairId} is listed more than once in ${csvFile}"
    }
    unmatchedMap[pairId] = hetThresh
  }

  return unmatchedMap
}

// HET_THRESH of a listed pair; "" for a pair that is not listed
def facetsHetThresh(unmatchedMap, idTumor, idNormal) {
  return unmatchedMap["${idTumor}__${idNormal}".toString()] ?: ""
}
