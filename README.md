# human-variant-pipeline

A Nextflow DSL2 portfolio project for reproducible human germline short-variant analysis on GRCh38. The entry workflow reads a local CSV samplesheet and checks each BAM, creates a BAI when the samplesheet omits it, and tests indexed access.

## Run the BAM check

From the project root with Java, Nextflow, Conda and the project environment (see below) available, run:

```sh
mkdir -p logs
nextflow -log logs/nextflow.log run . --input samplesheet.csv
```

With the downloaded example files beside the samplesheet, a successful run prints:

```text
NA12878    NA12878.bam    NA12878.bai
SAMtools quickcheck passed for NA12878
BAM index query passed for NA12878
```

Use one row per unique sample ID. The required columns are `sample_id` and `bam`. The optional `bai` column can be blank or omitted. Relative paths start at the samplesheet's directory. The workflow checks that each supplied path is a readable file. For each sample, Nextflow stages the BAM as `input.bam` in its own task directory and runs `samtools quickcheck -v input.bam`. SAMtools checks the header for reference sequences and looks for an intact end-of-file marker. A failure stops the run and the task tag identifies the sample. A supplied index must exist and be readable. Leave its field blank to request a new BAI for a coordinate-sorted BAM. [SAMtools quickcheck manual](https://www.htslib.org/doc/samtools-quickcheck.html)

In `main.nf`, `splitCsv(header: true)` emits one record per row. The `map` operator validates that record and returns a tuple of sample ID, BAM path and optional index path. The process takes the ID and BAM from that tuple and emits the sample ID after success. The workflow joins successful checks to the input records by sample ID. The `branch` operator routes records with a BAI directly to the index check and sends the rest through `samtools index -b`. Generated indexes live in the indexing task directory under `work/`. The `mix` operator reunites the two channels. For each pair, an explicit indexed query tests access to the first base of the first reference. Zero reads is a valid count. This spot check cannot establish that every index entry matches the BAM. [Nextflow operator reference](https://docs.seqera.io/nextflow/reference/operator)

## Development environment

| Tool | Initial check on Apple Silicon, macOS 15.6.1 | Role |
| --- | --- | --- |
| OpenJDK / Nextflow | 17.0.17 / 25.10.2 | Run the workflow |
| Git | 2.39.5 | Version control |
| nf-test | Missing from PATH | Pin a release for the first samplesheet tests and reuse it in GitHub Actions |
| Docker / Conda | Docker CLI 29.1.3, engine socket inaccessible in the development session. Conda 25.3.0 available | Select and test a pinned environment when adding the first tool process |
| SAMtools | Missing from PATH | Provide it through the process environment when BAM validation begins |

GATK, BCFtools and VEP enter at their respective milestones. The quickcheck task uses the SAMtools 1.21 project environment. [nf-test installation](https://www.nf-test.com/installation/)

## SAMtools environment for local BAM checks

Nextflow activates this environment for the task. For interactive SAMtools commands, activate it from the project root with `conda activate ./.conda-env`.
On a fresh checkout, create it first with `conda env create --prefix ./.conda-env --file environment.yml`.
With the example BAM in the project root, run `samtools quickcheck -v NA12878.bam` to check its header and end-of-file marker.

## Repository layout

The initial files are `main.nf` (entry workflow), `nextflow.config` (project metadata and engine requirement), `.gitignore` (runtime files and local data), and this README. Add directories as their first contents arrive:

| Planned path | Contents |
| --- | --- |
| `modules/local/` | One reusable tool process per module |
| `tests/` | nf-test suites and small, versioned fixtures |
| `.github/workflows/` | CI running the same pinned tests as local development |
| `conf/` | Executor and resource profiles as deployment targets expand |
| `data/` | Local copies of downloaded alignments and references, ignored by Git |

A process defines one task's inputs, command and outputs. A channel can emit one tuple per sample, keeping its ID, BAM and index together as independent tasks run concurrently. Joint genotyping introduces a deliberate point where the workflow waits for the cohort.

## First public test dataset

The example samplesheet uses the Broad Institute's downsampled NA12878 GRCh38 alignment. Save both files beside the samplesheet, or edit the paths to point to your local copies. This small dataset is suitable for testing input handling and indexing. Before variant calling, verify the assembly38 FASTA against the BAM sequence dictionary and select an interval with adequate coverage. [GATK test data](https://s3.amazonaws.com/gatk-test-data/gatk-test-data-readme.html) · [BAM](https://s3.amazonaws.com/gatk-test-data/wgs_bam/NA12878_20k_hg38/NA12878.bam) · [BAI](https://s3.amazonaws.com/gatk-test-data/wgs_bam/NA12878_20k_hg38/NA12878.bai)

## Implementation milestones

Complete each test before taking on the next milestone.

1. **Samplesheet ingestion.** Define CSV columns for sample ID, BAM and optional BAI, with relative paths resolved from the sheet. Emit one record per sample. Use nf-test and GitHub Actions to check two valid rows, duplicate IDs, missing columns and missing files.
2. **BAM validation and indexing.** Introduce a pinned SAMtools process environment. Check BAM integrity, coordinate sorting, read groups and reference compatibility. Reuse a valid supplied index or build one. Test both paths with an indexed region query and exercise a mismatched reference.
3. **Per-sample calling.** Pass the indexed BAM and matching FASTA, FAI and dictionary to GATK HaplotypeCaller. Use `-ERC GVCF` for reference-confidence output and `-L` for the small test interval. Check sample ID, indexed gVCF readability and interval coverage.
4. **Joint genotyping.** Add a second distinct sample covering the same interval. Start with CombineGVCFs and GenotypeGVCFs. Assert the cohort VCF contains both expected sample columns. Evaluate GenomicsDBImport when cohort size warrants it.
5. **Filtering and normalisation.** Expose SNP and indel filter thresholds in configuration. Apply GATK filter labels and normalise with BCFtools against the calling FASTA. Test expected labels and a known left-alignable indel with a small fixture.
6. **Functional annotation.** Pin VEP and its matching human GRCh38 cache release. Verify a known allele's consequence and preservation of sample genotypes. Size the cache before provisioning it.
7. **QC and reporting.** Summarise sample counts, SNPs, indels and filter outcomes. Compare report totals against a hand-checked VCF, including an empty callset.
8. **Optional gene prioritisation.** Intersect annotations with a versioned neurodegeneration gene list. Test a matching and a nonmatching gene. Gene membership supports research prioritisation and does not establish pathogenicity.

## Run the indexing tests

With the project SAMtools environment created and nf-test 0.9.2 on your PATH, run the suite from the repository root:

```sh
nf-test test tests/indexing.nf.test
```

The synthetic fixture under `tests/fixtures/` has one four-base alignment starting at position 1 on a toy contig. The supplied-index and missing-index cases both expect one overlapping read. Only the missing-index case needs an indexing task. The damaged-index case expects the workflow to fail in the index check for that sample. The test configuration exposes the query count in task stdout.

GitHub Actions runs the same suite on pushes and pull requests using Nextflow 25.10.2 and SAMtools 1.21. [nf-test installation](https://www.nf-test.com/installation/) · [Pipeline test syntax](https://www.nf-test.com/docs/testcases/nextflow_pipeline/)
