include { SAMTOOLS_QUICKCHECK } from './modules/local/samtools_quickcheck'

include { SAMTOOLS_INDEX } from './modules/local/samtools_index'
include { SAMTOOLS_CHECK_INDEX } from './modules/local/samtools_check_index'

def checkedPath(directory, value, sampleId) {
    def path = directory.resolve(value).normalize()
    if (!path.isFile() || !path.canRead()) {
        error "Missing or unreadable file for sample ${sampleId}: ${path}"
    }
    return path
}

workflow {
    if (!params.input) {
        error 'Provide a samplesheet with --input samplesheet.csv'
    }

    def sheet = file(params.input, checkIfExists: true, glob: false)
    if (!sheet.isFile()) {
        error "Expected a CSV file: ${sheet}"
    }

    def seenIds = [] as Set
    samples = channel.of(sheet)
        .splitCsv(header: true, strip: true)
        .ifEmpty { error 'Samplesheet contains no sample rows' }
        .map { row ->
            if (!row.sample_id || !row.bam) {
                error 'Every row needs sample_id and bam values'
            }
            if (!seenIds.add(row.sample_id)) {
                error "Duplicate sample_id: ${row.sample_id}"
            }
            def bam = checkedPath(sheet.parent, row.bam, row.sample_id)
            def bai = row.bai ? checkedPath(sheet.parent, row.bai, row.sample_id) : null
            tuple(row.sample_id, bam, bai)
        }

    samples.view { id, bam, bai -> "${id}\t${bam.name}\t${bai?.name ?: '(no index supplied)'}" }
    bamInputs = samples.map { id, bam, bai -> tuple(id, bam) }
    passed = SAMTOOLS_QUICKCHECK(bamInputs)
    passed.view { id -> "SAMtools quickcheck passed for ${id}" }

    // Match successful checks to their samples by ID before routing them.
    routes = samples.join(passed.map { id -> tuple(id) })
        .branch { id, bam, bai ->
            supplied: bai != null
            missing: true
        }

    needsIndex = routes.missing.map { id, bam, bai -> tuple(id, bam) }
    built = SAMTOOLS_INDEX(needsIndex)
    indexed = routes.supplied.mix(built)
    SAMTOOLS_CHECK_INDEX(indexed).view { id, bam, bai -> "BAM index query passed for ${id}" }
}
