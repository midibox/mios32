# $Id$

if [[ "$1" == "" ]]; then
  echo "SYNTAX: release.sh <release-directory>"
  exit 1
fi

RELEASE_DIR=$1

if [[ -e $RELEASE_DIR ]]; then
  echo "ERROR: the release directory '$RELEASE_DIR' already exists!"
  exit 1
fi

# the package contains the committed review (skill app-setup, "Release order")
if [[ -n "$(git status --porcelain -- review)" ]]; then
  echo "ERROR: review/ has uncommitted changes: commit the review before the release!"
  exit 1
fi

###############################################################################
echo "Creating $RELEASE_DIR"

mkdir $RELEASE_DIR
cp README.md $RELEASE_DIR

###############################################################################
echo "Building for MBHP_CORE_STM32"

make cleanall
export MIOS32_FAMILY=STM32F10x
export MIOS32_PROCESSOR=STM32F103RE
export MIOS32_BOARD=MBHP_CORE_STM32
export MIOS32_LCD=universal
mkdir -p $RELEASE_DIR/$MIOS32_BOARD
make > $RELEASE_DIR/$MIOS32_BOARD/log.txt || exit 1
cp project.hex $RELEASE_DIR/$MIOS32_BOARD
cp project_build/project.bin $RELEASE_DIR/$MIOS32_BOARD

###############################################################################
echo "Building for MBHP_CORE_STM32F4"

make cleanall
export MIOS32_FAMILY=STM32F4xx
export MIOS32_PROCESSOR=STM32F407VG
export MIOS32_BOARD=MBHP_CORE_STM32F4
export MIOS32_LCD=universal
mkdir -p $RELEASE_DIR/$MIOS32_BOARD
make > $RELEASE_DIR/$MIOS32_BOARD/log.txt || exit 1
cp project.hex $RELEASE_DIR/$MIOS32_BOARD
cp project_build/project.bin $RELEASE_DIR/$MIOS32_BOARD

###############################################################################
echo "Building for MBHP_CORE_LPC17 (LPC1768)"

make cleanall
export MIOS32_FAMILY=LPC17xx
export MIOS32_PROCESSOR=LPC1768
export MIOS32_BOARD=MBHP_CORE_LPC17
export MIOS32_LCD=universal
mkdir -p $RELEASE_DIR/MBHP_CORE_LPC1768
make > $RELEASE_DIR/MBHP_CORE_LPC1768/log.txt || exit 1
cp project.hex $RELEASE_DIR/MBHP_CORE_LPC1768
cp project_build/project.bin $RELEASE_DIR/MBHP_CORE_LPC1768

###############################################################################
echo "Building for MBHP_CORE_LPC17 (LPC1769)"

make cleanall
export MIOS32_FAMILY=LPC17xx
export MIOS32_PROCESSOR=LPC1769
export MIOS32_BOARD=MBHP_CORE_LPC17
export MIOS32_LCD=universal
mkdir -p $RELEASE_DIR/MBHP_CORE_LPC1769
make > $RELEASE_DIR/MBHP_CORE_LPC1769/log.txt || exit 1
cp project.hex $RELEASE_DIR/MBHP_CORE_LPC1769
cp project_build/project.bin $RELEASE_DIR/MBHP_CORE_LPC1769

###############################################################################
# review pages: copy the committed review (made before the release with
# make gen_review, see skill app-setup "Release order"); open
# review/index.html in a browser
echo "Copying the review"
cp -R review $RELEASE_DIR
find $RELEASE_DIR/review -name .DS_Store -delete

###############################################################################
make cleanall
echo "Done!"

