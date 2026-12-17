include { DoFacets }                   from '../process/Facets/DoFacets'
include { DoFacetsRefit }              from '../process/Facets/DoFacetsRefit'
include { DoFacetsPreviewQC }          from '../process/Facets/DoFacetsPreviewQC'
include { facetsDipLogRMap; isFacetsRefit; facetsUseFit; facetsUnmatchedMap; facetsHetThresh } from '../function/facets_diplogr'

workflow facets_wf
{
  take:
    bamFiles

  main:
    referenceMap = params.referenceMap
    targetsMap   = params.targetsMap
    outputDir = "facets${params.facets.R_lib}c${params.facets.cval}pc${params.facets.purity_cval}"
    customScripts = workflow.projectDir + "/containers/facets-suite-preview-htstools"

    // Pairs with a manual dipLogR (params.facetsDipLogR); empty if unset
    def dipLogRMap = facetsDipLogRMap()

    if (dipLogRMap) {
      bamFiles
        .map{ "${it[0]}__${it[1]}".toString() }
        .toList()
        .subscribe{ pairIds ->
          def missing = dipLogRMap.keySet() - pairIds
          if (missing) {
            error "facetsDipLogR: pairs not in this run: ${missing.join(', ')}"
          }
        }
    }

    // Pairs whose normal is from another person (params.facetsUnmatched);
    // empty if unset
    def unmatchedMap = facetsUnmatchedMap()

    if (unmatchedMap) {
      bamFiles
        .map{ "${it[0]}__${it[1]}".toString() }
        .toList()
        .subscribe{ pairIds ->
          def missing = unmatchedMap.keySet() - pairIds
          if (missing) {
            error "facetsUnmatched: pairs not in this run: ${missing.join(', ')}"
          }
        }
    }

    // Each pair with its het threshold: "" for a matched pair
    DoFacets(
      bamFiles.map{ it + [facetsHetThresh(unmatchedMap, it[0], it[1])] },
      referenceMap.facetsVcf,
      customScripts,
      outputDir
    )

    // Refit the listed pairs from the DoFacets snp-pileup
    DoFacets.out.Facets4FacetsPreview
      .filter{ isFacetsRefit(dipLogRMap, it[0], it[1]) }
      .map{ idTumor, idNormal, target, facetsFiles, snpPileup, facetsDir ->
        [idTumor, idNormal, target, snpPileup, dipLogRMap["${idTumor}__${idNormal}".toString()], facetsHetThresh(unmatchedMap, idTumor, idNormal)]
      }.set{ facetsRefitInput }

    DoFacetsRefit(
      facetsRefitInput,
      customScripts,
      outputDir
    )

    // For each output: the DoFacets fit for unlisted pairs plus the
    // DoFacetsRefit fit for listed pairs

    // FacetsOutput is a list of files with no ids; the pair is known by
    // its "<T>__<N>.qc.txt" file
    DoFacets.out.FacetsOutput
      .filter{ files ->
        def names = (files instanceof List ? files : [files])*.name
        !dipLogRMap.keySet().any{ pairId -> "${pairId}.qc.txt".toString() in names }
      }
      .mix(DoFacetsRefit.out.FacetsOutput)
      .set{ FacetsOutput }

    Facets4FacetsPreview               = facetsUseFit(dipLogRMap, DoFacets.out.Facets4FacetsPreview, DoFacetsRefit.out.Facets4FacetsPreview)
    facetsPurity                       = facetsUseFit(dipLogRMap, DoFacets.out.facetsPurity, DoFacetsRefit.out.facetsPurity)
    facetsForMafAnno                   = facetsUseFit(dipLogRMap, DoFacets.out.facetsForMafAnno, DoFacetsRefit.out.facetsForMafAnno)
    FacetsQC4MetaDataParser            = facetsUseFit(dipLogRMap, DoFacets.out.FacetsQC4MetaDataParser, DoFacetsRefit.out.FacetsQC4MetaDataParser)
    FacetsRunSummary                   = facetsUseFit(dipLogRMap, DoFacets.out.FacetsRunSummary, DoFacetsRefit.out.FacetsRunSummary)
    FacetsHisensCNV4HrDetect           = facetsUseFit(dipLogRMap, DoFacets.out.FacetsHisensCNV4HrDetect, DoFacetsRefit.out.FacetsHisensCNV4HrDetect)
    FacetsHisensCNV4HrDetectFiltered   = facetsUseFit(dipLogRMap, DoFacets.out.FacetsHisensCNV4HrDetectFiltered, DoFacetsRefit.out.FacetsHisensCNV4HrDetectFiltered)
    FacetsHisensSampleStatistics4BRASS = facetsUseFit(dipLogRMap, DoFacets.out.FacetsHisensSampleStatistics4BRASS, DoFacetsRefit.out.FacetsHisensSampleStatistics4BRASS)
    FacetsPurityCNV4HrDetect           = facetsUseFit(dipLogRMap, DoFacets.out.FacetsPurityCNV4HrDetect, DoFacetsRefit.out.FacetsPurityCNV4HrDetect)
    FacetsPurityCNV4HrDetectFiltered   = facetsUseFit(dipLogRMap, DoFacets.out.FacetsPurityCNV4HrDetectFiltered, DoFacetsRefit.out.FacetsPurityCNV4HrDetectFiltered)
    FacetsPuritySampleStatistics4BRASS = facetsUseFit(dipLogRMap, DoFacets.out.FacetsPuritySampleStatistics4BRASS, DoFacetsRefit.out.FacetsPuritySampleStatistics4BRASS)

    DoFacetsPreviewQC(Facets4FacetsPreview)

    FacetsRunSummary.combine(DoFacetsPreviewQC.out.FacetsPreviewOut, by:[0,1]).set{ FacetsQC4Aggregate }      // idTumor, idNormal, summaryFiles, qcFiles
    FacetsRunSummary.combine(DoFacetsPreviewQC.out.FacetsPreviewOut, by:[0,1]).set{ FacetsQC4SomaticMultiQC } // idTumor, idNormal, summaryFiles, qcFiles
    FacetsQC4Aggregate.map{ idTumor, idNormal, summaryFiles, qcFiles ->
      ["placeholder",idTumor, idNormal, summaryFiles, qcFiles]
    }.set{ FacetsQC4Aggregate }

    facetsUseFit(dipLogRMap, DoFacets.out.facets4Aggregate, DoFacetsRefit.out.facets4Aggregate)
      .map{
        ["placeHolder"] + it
      }.set{facets4Aggregate}

    facetsUseFit(dipLogRMap, DoFacets.out.FacetsArmGeneOutput, DoFacetsRefit.out.FacetsArmGeneOutput)
      .map{
        ["placeHolder"] + it
      }.set{FacetsArmGeneOutput}

  emit:
    snpPileupOutput            = DoFacets.out.snpPileupOutput
    FacetsOutput               = FacetsOutput
    facets4Aggregate           = facets4Aggregate
    facetsPurity               = facetsPurity
    facetsForMafAnno           = facetsForMafAnno
    Facets4FacetsPreview       = Facets4FacetsPreview
    FacetsArmGeneOutput        = FacetsArmGeneOutput
    FacetsQC4MetaDataParser    = FacetsQC4MetaDataParser
    FacetsRunSummary           = FacetsRunSummary
    FacetsPreviewOut           = DoFacetsPreviewQC.out.FacetsPreviewOut
    FacetsQC4Aggregate         = FacetsQC4Aggregate
    FacetsQC4SomaticMultiQC    = FacetsQC4SomaticMultiQC
    FacetsHisensCNV4HrDetect            = FacetsHisensCNV4HrDetect
    FacetsHisensCNV4HrDetectFiltered    = FacetsHisensCNV4HrDetectFiltered
    FacetsHisensSampleStatistics4BRASS  = FacetsHisensSampleStatistics4BRASS
    FacetsPurityCNV4HrDetect            = FacetsPurityCNV4HrDetect
    FacetsPurityCNV4HrDetectFiltered    = FacetsPurityCNV4HrDetectFiltered
    FacetsPuritySampleStatistics4BRASS  = FacetsPuritySampleStatistics4BRASS

}
