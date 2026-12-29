process SAMTOOLS_INDEX {
    tag "${sampleId}"

    input:
    tuple val(sampleId), path('input.bam')

    output:
    tuple val(sampleId), path('input.bam'), path('input.bam.bai')

    script:
    '''
    samtools index -b input.bam input.bam.bai
    '''
}
