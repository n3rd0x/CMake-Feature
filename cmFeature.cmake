# ************************************************************
# Permission is hereby granted, free of charge, to any person obtaining a
# copy of this software and associated documentation files (the "Software"),
# to deal in the Software without restriction, including without limitation
# the rights to use, copy, modify, merge, publish, distribute, sublicense,
# and/or sell copies of the Software, and to permit persons to whom the
# Software is furnished to do so, subject to the following conditions:
#
# The above copyright notice and this permission notice shall be
# included in all copies or substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
# EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES
# OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
# NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE
# LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION
# OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION
# WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
# ************************************************************
#
# CMake-Feature entry point. Include this single file after project():
#
#   project(MyProject VERSION 1.0.0 LANGUAGES CXX)
#   include("${CMAKE_CURRENT_SOURCE_DIR}/Sub-Repos/CMake-Feature/cmFeature.cmake")
#   cm_compiler_cxx_standard(17)
#   cm_initialise_cmake_system()
#
# Commands are snake_case, defined and called the same way: cm_<name>
# (internal: cm_internal_<name>). Conventions: .agents/skills/cmake-feature/SKILL.md
# ************************************************************
include_guard(GLOBAL)

if(CMAKE_VERSION VERSION_LESS 3.19)
    message(FATAL_ERROR "CMake-Feature requires CMake 3.19 or newer (found ${CMAKE_VERSION}).")
endif()

set(CM_FEATURE_VERSION "2.0.0")
set(CM_FEATURE_DIR "${CMAKE_CURRENT_LIST_DIR}")

# Order matters: later modules use the message and utility commands.
foreach(_module
    cmMessage
    cmUtils
    cmCompiler
    cmProject
    cmFiles
    cmInstall
    cmQt
)
    include("${CM_FEATURE_DIR}/Modules/${_module}.cmake")
endforeach()
unset(_module)

cm_verbose("CMake-Feature ${CM_FEATURE_VERSION} loaded from ${CM_FEATURE_DIR}")
