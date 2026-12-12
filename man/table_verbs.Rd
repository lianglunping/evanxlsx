\name{table_verbs}
\alias{table_verbs}
\alias{mutate}
\alias{filter}
\alias{select}
\alias{rename}
\alias{arrange}
\alias{desc}
\alias{distinct}
\alias{group_by}
\alias{ungroup}
\alias{summarise}
\alias{summarize}
\alias{count}
\alias{n}
\alias{across}
\alias{all_of}
\alias{starts_with}
\alias{if_else}
\alias{case_when}
\alias{coalesce}
\alias{na_if}
\alias{left_join}
\alias{inner_join}
\alias{bind_rows}
\alias{pull}
\alias{collect}
\alias{vroom}
\title{Common table operations available after loading evanxlsx}
\description{
These functions are re-exported directly from dplyr and vroom.
Their arguments and return types are those of the original functions.
}
\details{
\describe{
\item{Read text}{\code{vroom()} is the original \code{vroom::vroom()} reader.
It has its own type inference, missing values and ALTREP settings.
Use \code{import()} for identifier protection, consistent batch options
and native Polars file scans.}
\item{Choose and order}{\code{filter}, \code{select}, \code{rename},
\code{arrange}, \code{desc}, \code{distinct}, \code{all_of}, \code{starts_with}.}
\item{Transform}{\code{mutate}, \code{across}, \code{if_else}, \code{case_when},
\code{na_if}, \code{coalesce}.}
\item{Aggregate}{\code{group_by}, \code{ungroup}, \code{summarise},
\code{summarize}, \code{count}, \code{n}.}
\item{Combine and retrieve}{\code{left_join}, \code{inner_join}, \code{bind_rows},
\code{pull}, \code{collect}.}
}
Use \code{stats::filter()} for time series. If another package masks a
function, qualify it, e.g. \code{evanxlsx::select()}.
With a compatible optional tidypolars installation, importing a lazy query
registers its dplyr methods without attaching tidypolars. Only supported
verbs and expressions can be translated. \code{collect(q)} executes the
query and returns an R tibble. \code{q$collect()} gives a Polars DataFrame.
For exact identifiers declare them as character on input.
}
\seealso{\code{\link{import}}, \code{\link[dplyr]{mutate}},
\code{\link[dplyr]{filter}}, \code{\link[dplyr]{select}},
\code{\link[vroom]{vroom}}}
\examples{
x <- data.frame(id = c("001", "002"), value = c(2, 4))
x |> filter(value > 2) |> mutate(doubled = 2 * value) |> select(id, doubled)
}
