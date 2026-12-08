# Native D array and BetterCArray benchmark

Two runs on the same machine showed lower median append time for `BetterCArray!int` at every tested size. At 1,048,576 elements, the built-in array took about 24.7 ms to append from empty and `BetterCArray` took about 1.01 ms. Sequential reads at that size took about 0.60–0.62 ms for both implementations.

## Reproduction

Run from the repository root. CPU affinity is optional for reproduction on other hosts.

```bash
taskset -c 2 bash tests/12-array-stress/benchmark.sh
```

Both runs used an Intel Core i7-8750H under x86-64 WSL2 Linux `6.18.40.1-microsoft-standard-WSL2`, with LDC 1.43.0, DMD frontend 2.113.0, and LLVM 22.1.8. The script builds one native executable with `-O3` and DRuntime linked. Both implementations use their normal allocation paths.

## Method

Each implementation performs four warm-up trials and 21 measured trials per size. Trial order alternates between implementations. Each trial starts with an empty array and an explicit D GC collection outside the timed intervals. The append interval includes allocation, growth, and the BetterC append failure check. Immediately afterward, the read interval sums the elements through the same slice-based function for both arrays. Length and checksum validation, printing, and cleanup are outside the timed intervals.

## Results

Times are the median nanoseconds per element for each run. Append GC collections are summed across the 21 measured trials in each row.

| Elements | Implementation | Append run 1 | Append run 2 | Read run 1 | Read run 2 | Append GC collections, runs 1 and 2 |
| ---: | --- | ---: | ---: | ---: | ---: | --- |
| 1,024 | Built-in D array | 50.000 | 25.879 | 0.781 | 0.488 | 0, 0 |
| 1,024 | BetterCArray | 3.027 | 1.270 | 0.781 | 0.488 | 0, 0 |
| 65,536 | Built-in D array | 36.050 | 23.502 | 0.839 | 0.542 | 0, 0 |
| 65,536 | BetterCArray | 1.064 | 0.951 | 0.645 | 0.484 | 0, 0 |
| 1,048,576 | Built-in D array | 23.618 | 23.571 | 0.591 | 0.593 | 0, 0 |
| 1,048,576 | BetterCArray | 0.961 | 0.961 | 0.572 | 0.578 | 0, 0 |

The largest append workload showed about a 24.5× difference in both runs. The smaller measurements varied more across runs, and the shortest reads took under one microsecond in total. These measurements describe scalar append from empty and sequential traversal on this native toolchain. The append results include each implementation's growth and allocation policy, and the timing does not isolate which mechanism accounts for the difference. The explicit collections between trials mean that applications which accumulate garbage during gameplay may see different costs.
