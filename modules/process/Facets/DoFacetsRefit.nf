// Refit FACETS for one pair with a manual dipLogR.
//
// Reuses the snp-pileup made by DoFacets and reruns the fit half of
// DoFacets with --dipLogR. The purity fit uses the given dipLogR and the
// hisens fit reuses the purity fit's dipLogR (run-facets-wrapper-tempo.R).
// A pair listed in params.facetsUnmatched is refit in unmatched mode.
// Outputs, file names and publish paths match DoFacets, so downstream
// processes and the published layout are unchanged.

process DoFacetsRefit {
  tag "${idTumor + "__" + idNormal}"

  publishDir "${params.outDir}/somatic/${tag}/facets/${tag}", mode: params.publishDirMode, pattern: "${tag}_OUT.txt"
  publishDir "${params.outDir}/somatic/${tag}/facets/${tag}", mode: params.publishDirMode, pattern: "${outputDir}/*.{Rdata,png,out,seg,txt}"

  input:
    tuple val(idTumor), val(idNormal), val(target), path(snpPileup), val(dipLogR), val(hetThresh)
    path(custom_scripts)
    val(outputDir)

  output:
    path("${outputDir}/*"), emit: FacetsOutput
    tuple val(idTumor), val(idNormal), path("*/*_purity.seg"), path("*/*_hisens.seg"), path("*_OUT.txt"), path("*/*.arm_level.txt"), path("*/*.gene_level.txt"), emit: facets4Aggregate
    tuple val(idTumor), val(idNormal), val(target), path("${outputDir}/*purity.out"), emit: facetsPurity
    tuple val(idTumor), val(idNormal), val(target), path("${outputDir}/*hisens.Rdata"), val(outputDir), emit: facetsForMafAnno
    tuple val(idTumor), val(idNormal), val(target), path("${outputDir}/*.{Rdata,png,out,seg,txt}"), path("${idTumor}__${idNormal}.snp_pileup.gz", includeInputs: true), val(outputDir), emit: Facets4FacetsPreview
    tuple val(idTumor), val(idNormal), path("*/*.*_level.txt"), emit: FacetsArmGeneOutput
    tuple val(idTumor), val(idNormal), val(target), path("*/*.qc.txt"), emit: FacetsQC4MetaDataParser
    tuple val(idTumor), val(idNormal), path("*_OUT.txt"), emit: FacetsRunSummary
    tuple val(idTumor), val(idNormal), val(target), path("${tag}_hisens.facets.copynumber.csv"), emit: FacetsHisensCNV4HrDetect
    tuple val(idTumor), val(idNormal), val(target), path("${tag}_hisens.facets.filtered.copynumber.csv"), emit: FacetsHisensCNV4HrDetectFiltered
    tuple val(idTumor), val(idNormal), val(target), path("${tag}_hisens.samplestatistics.txt"), emit: FacetsHisensSampleStatistics4BRASS
    tuple val(idTumor), val(idNormal), val(target), path("${tag}_purity.facets.copynumber.csv"), emit: FacetsPurityCNV4HrDetect
    tuple val(idTumor), val(idNormal), val(target), path("${tag}_purity.facets.filtered.copynumber.csv"), emit: FacetsPurityCNV4HrDetectFiltered
    tuple val(idTumor), val(idNormal), val(target), path("${tag}_purity.samplestatistics.txt"), emit: FacetsPuritySampleStatistics4BRASS

  script:
  tag = "${idTumor}__${idNormal}"
  // As in DoFacets: a pair listed in params.facetsUnmatched stays
  // unmatched in the refit
  unmatchedArgs = hetThresh ? "--unmatched --het-thresh ${hetThresh}" : ""
  """
  touch .Rprofile

  mkdir ${outputDir}

  set +e
  i=1
  seed=\$((${params.facets.seed}-1))
  attemptNumber=0

  while [ \$i -eq 1 ]
  do
  attemptNumber=\$(( attemptNumber + 1 ))
  if [ \$attemptNumber -gt 4 ]; then
    break
  fi
  seed=\$((seed+i))

  Rscript ${custom_scripts}/run-facets-wrapper-tempo.R \\
    --cval ${params.facets.cval} \\
    --snp-window-size ${params.facets.snp_nbhd} \\
    --normal-depth ${params.facets.ndepth} \\
    --min-nhet ${params.facets.min_nhet} \\
    --purity-cval ${params.facets.purity_cval} \\
    --purity-min-nhet ${params.facets.purity_min_nhet} \\
    --genome ${params.facets.genome} \\
    --counts-file ${snpPileup} \\
    --sample-id ${tag} \\
    --directory ${outputDir} \\
    --facets-lib-path /usr/local/lib/R/site-library \\
    --seed \$seed \\
    --dipLogR=${dipLogR} \\
    ${unmatchedArgs} \\
    --everything \\
    --legacy-output T

  i=\$?
  done
  set -e

  python3 /usr/bin/summarize_project.py \\
    -p ${tag} \\
    -c ${outputDir}/*cncf.txt \\
    -o ${outputDir}/*out \\
    -s ${outputDir}/*seg

  Rscript ${custom_scripts}/generate_samplestatistics.R \\
    ${outputDir}/${tag}_hisens.Rdata \\
    ${tag}_hisens

  Rscript ${custom_scripts}/generate_samplestatistics.R \\
    ${outputDir}/${tag}_purity.Rdata \\
    ${tag}_purity
  """
}
