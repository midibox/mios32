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
cp CHANGELOG.md $RELEASE_DIR
mkdir -p $RELEASE_DIR/doc
cp doc/AI_COMPOSE.md $RELEASE_DIR/doc

mkdir -p $RELEASE_DIR/hwcfg/standard_v4
cp hwcfg/standard_v4/MBSEQ_HW.V4 $RELEASE_DIR/hwcfg/standard_v4
mkdir -p $RELEASE_DIR/hwcfg/tk
cp hwcfg/tk/MBSEQ_HW.V4 $RELEASE_DIR/hwcfg/tk
mkdir -p $RELEASE_DIR/hwcfg/wilba
cp hwcfg/wilba/MBSEQ_HW.V4 $RELEASE_DIR/hwcfg/wilba
mkdir -p $RELEASE_DIR/hwcfg/wilba_tpd
cp hwcfg/wilba_tpd/MBSEQ_HW.V4 $RELEASE_DIR/hwcfg/wilba_tpd
mkdir -p $RELEASE_DIR/hwcfg/midiphy_rh
cp hwcfg/midiphy_rh/MBSEQ_HW.V4 $RELEASE_DIR/hwcfg/midiphy_rh
mkdir -p $RELEASE_DIR/hwcfg/midiphy_lh
cp hwcfg/midiphy_lh/MBSEQ_HW.V4 $RELEASE_DIR/hwcfg/midiphy_lh
cp hwcfg/README.md $RELEASE_DIR/hwcfg

###############################################################################
configs=( MBHP_CORE_STM32 MBHP_CORE_LPC17 MBHP_CORE_STM32F4 )
for i in "${configs[@]}"; do
  echo "Building for $i"
  source ../../../source_me_${i}
  make cleanall
  mkdir -p $RELEASE_DIR/$MIOS32_BOARD
  make > $RELEASE_DIR/$MIOS32_BOARD/log.txt || exit 1
  cp project.hex $RELEASE_DIR/$MIOS32_BOARD
done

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

