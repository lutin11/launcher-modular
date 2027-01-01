list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/../../cmake")
include(LauncherModularPlugin)

launchermodular_add_plugin(CalculatorHelper
    SOURCES
        plugin.cpp
        calculatorhelper.cpp
)
