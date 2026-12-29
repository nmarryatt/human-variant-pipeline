process SAMTOOLS_QUICKCHECK {
    tag "${sampleId}"

    input:
    tuple val(sampleId), path('input.bam')

    output:
    val sampleId

    script:
    '''
    samtools quickcheck -v input.bam
    '''
}
