#!/bin/bash
#
# Build and check an R package with `R CMD check --as-cran` against local R
# builds in ~/src/svn/r-<version>, each with its own library ~/R/r-<version>.
#
# Usage: testplatforms.sh [-p package_dir] [r-version ...]
#   -p  package source directory (default: ~/bioc/BiocManager)
#   r-version  one or more of e.g. 4-5 4-6 devel (default: 4-5 4-6 devel)

usage() {
    echo "Usage: $0 [-p package_dir] [r-version ...]" >&2
    exit 1
}

PKG_DIR="$HOME/bioc/BiocManager"
while getopts "p:h" opt; do
    case $opt in
        p) PKG_DIR=$OPTARG ;;
        *) usage ;;
    esac
done
shift $((OPTIND - 1))

PKG_DIR=$(cd "$PKG_DIR" 2>/dev/null && pwd) || {
    echo "Package directory not found" >&2; usage
}
if [ ! -f "$PKG_DIR/DESCRIPTION" ]; then
    echo "No DESCRIPTION file in $PKG_DIR" >&2
    exit 1
fi
PKG=$(awk -F': *' '$1 == "Package" { print $2; exit }' "$PKG_DIR/DESCRIPTION")

if [ $# -eq 0 ]; then
    version=( "4-5" "4-6" "devel" )
else
    version=( "$@" )
fi

CRAN='https://cloud.r-project.org/'

for rver in "${version[@]}"
do
    RBIN="$HOME/src/svn/r-${rver}/inst/bin/R"
    if [ ! -x "$RBIN" ]; then
        echo "No R found at $RBIN"
        exit 1
    fi

    export R_LIBS_USER="$HOME/R/r-${rver}"
    echo "Setting R_LIBS_USER = \"$R_LIBS_USER\""
    mkdir -p "$R_LIBS_USER"

    ## install the package's dependencies (incl. Suggests) from CRAN and,
    ## when remotes knows the matching Bioconductor version, Bioconductor
    "$RBIN" --vanilla -e "options(Ncpus = 24); if (!requireNamespace('remotes', quietly = TRUE)) install.packages('remotes', repos = '$CRAN'); repos <- c(CRAN = '$CRAN', tryCatch(remotes::bioc_install_repos(), error = function(e) character())); remotes::install_deps('$PKG_DIR', dependencies = TRUE, repos = repos, upgrade = 'never')"

    "$RBIN" --vanilla -e "if (requireNamespace('testthat', quietly = TRUE) && packageVersion('testthat') < '3.3.0') remotes::install_github('r-lib/testthat')"

    cd "$R_LIBS_USER" || exit 1
    rm -rf "${PKG}"_*

    echo "** $RBIN --vanilla CMD INSTALL $PKG_DIR"

    "$RBIN" --vanilla CMD INSTALL "$PKG_DIR"

    echo "** $RBIN --vanilla CMD build $PKG_DIR"

    "$RBIN" --vanilla CMD build "$PKG_DIR"

    TARBALL=$(echo "${PKG}"_*.tar.gz)

    echo "** _R_CHECK_FORCE_SUGGESTS_=FALSE _R_CHECK_DEPENDS_ONLY=TRUE $RBIN --vanilla CMD check --as-cran ${TARBALL}"
    _R_CHECK_FORCE_SUGGESTS_=FALSE _R_CHECK_DEPENDS_ONLY=TRUE \
        "$RBIN" --vanilla CMD check --as-cran "${TARBALL}"

    if [ $? -ne 0 ]; then
        echo "Unable to check package without errors"
        echo "** Removing tarball... rm ${TARBALL}"
        rm "${TARBALL}"
        exit 2
    fi
done
