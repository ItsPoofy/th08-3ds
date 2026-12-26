# Apply native runtime adapters in their dependency order.
# The module order also preserves deferred source-transformation preimages.
include("${CMAKE_CURRENT_LIST_DIR}/RuntimeBootstrap.cmake")
include("${CMAKE_CURRENT_LIST_DIR}/RuntimeProjectileSetup.cmake")
include("${CMAKE_CURRENT_LIST_DIR}/RuntimeItemAndSimulation.cmake")
include("${CMAKE_CURRENT_LIST_DIR}/RuntimeDrawing.cmake")
include("${CMAKE_CURRENT_LIST_DIR}/RuntimeDialogueRaster.cmake")
include("${CMAKE_CURRENT_LIST_DIR}/RuntimeStageLoading.cmake")
include("${CMAKE_CURRENT_LIST_DIR}/RuntimeLateRendering.cmake")
include("${CMAKE_CURRENT_LIST_DIR}/RuntimeLateItemSimulation.cmake")
include("${CMAKE_CURRENT_LIST_DIR}/RuntimeItemDrawing.cmake")
