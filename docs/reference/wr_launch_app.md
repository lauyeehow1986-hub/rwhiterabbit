# Launch the Interactive rwhiterabbit Shiny Application

Opens an optional interactive `'Shiny'` interface for profiling local
source files with k-anonymity and PII controls, inspecting field/value
profiles, and downloading Excel, JSON codebook, HTML, or synthetic CSV
outputs. Requires the optional `'shiny'` package.

## Usage

``` r
wr_launch_app(launch.browser = TRUE)
```

## Arguments

- launch.browser:

  Logical; open the system web browser. Default `TRUE`.

## Value

Invisibly returns `NULL`; called for the side effect of running the
interactive `'Shiny'` application.

## Examples

``` r
if (FALSE) { # interactive() && requireNamespace("shiny", quietly = TRUE)
wr_launch_app(launch.browser = FALSE)
}
```
