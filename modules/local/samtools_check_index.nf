process SAMTOOLS_CHECK_INDEX {
    tag "${sampleId}"

    input:
    tuple val(sampleId), path('input.bam'), path('input.bam.bai')

    output:
    tuple val(sampleId), path('input.bam'), path('input.bam.bai')

    script:
    '''
    set -o pipefail
    # Query the first base of the first reference. Zero overlapping reads is valid.
    samtools view -H input.bam > header.sam
    contig=$(awk -F '\t' '$1 == "@SQ" {
        for (i = 2; i <= NF; i++) {
            if ($i ~ /^SN:/) { print substr($i, 4); exit }
        }
    }' header.sam)
    samtools view -c -X input.bam input.bam.bai "${contig}:1-1"
    '''
}
