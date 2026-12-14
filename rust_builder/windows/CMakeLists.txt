# The Flutter tooling requires that developers have a version of Visual Studio
# installed that includes CMake 3.14 or later. You should not increase this
# version, as doing so will cause the plugin to fail to compile for some
# customers of the plugin.
cmake_minimum_required(VERSION 3.14)

# Project-level configuration.
set(PROJECT_NAME "pili_net")
project(${PROJECT_NAME} LANGUAGES CXX)

include("../cargokit/cmake/cargokit.cmake")

# cargokit copies the built library into ${CMAKE_CURRENT_BINARY_DIR}/<config>
# from the build tool, and nothing creates that directory: MSBuild makes the
# intermediate one but not the output one. Create it for every configuration
# here so the copy has somewhere to land.
foreach(config ${CMAKE_CONFIGURATION_TYPES})
  file(MAKE_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/${config}")
endforeach()

# Flutter configures this plugin through windows/flutter/ephemeral/.plugin_symlinks,
# and Windows collapses ".." lexically before following that junction, so the
# relative ../../rust/pili_net would land in .plugin_symlinks/rust/pili_net.
# Build the manifest path from the app's real source directory instead.
get_filename_component(pili_net_manifest "${CMAKE_SOURCE_DIR}/../rust/pili_net" ABSOLUTE)
apply_cargokit(${PROJECT_NAME} "${pili_net_manifest}" pili_net "")

# List of absolute paths to libraries that should be bundled with the plugin.
# This list could contain prebuilt libraries, or libraries created by an
# external build triggered from this build file.
set(pili_net_bundled_libraries
  "${${PROJECT_NAME}_cargokit_lib}"
  PARENT_SCOPE
)
