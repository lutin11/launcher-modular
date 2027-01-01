list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/../../cmake")
include(LauncherModularPlugin)

find_package(OpenSSL REQUIRED COMPONENTS Crypto)

launchermodular_add_plugin(SecureStore
    SOURCES
        securestore.cpp
        plugin.cpp
        securestore.h
        plugin.h
    LIBRARIES OpenSSL::Crypto
)
