# Support for parsing bash scripts with tree-sitter (https://tree-sitter.github.io)
#
# KCOV_TREE_SITTER selects where tree-sitter and its bash grammar come from:
#
#   AUTO     Use the system libraries (found with pkg-config) if both are
#            available, otherwise use the bundled sources. If those can't be
#            fetched either, build without tree-sitter (the default).
#   SYSTEM   Require the system libraries.
#   BUNDLED  Require the bundled sources, built and linked statically.
#   OFF      Don't use tree-sitter. kcov then uses its built-in, line-based
#            bash parser.
#
# The bundled sources are pinned versions, cloned with git at configure
# time. To build offline, set KCOV_TREE_SITTER_SOURCE_DIR and
# KCOV_TREE_SITTER_BASH_SOURCE_DIR to checkouts of these versions.
#
# Sets KCOV_TREE_SITTER_FOUND and KCOV_TREE_SITTER_LIBRARIES.

set (KCOV_TREE_SITTER "AUTO" CACHE STRING "Use tree-sitter to parse bash scripts: AUTO, SYSTEM, BUNDLED or OFF")
set_property (CACHE KCOV_TREE_SITTER PROPERTY STRINGS AUTO SYSTEM BUNDLED OFF)
set (KCOV_TREE_SITTER_SOURCE_DIR "" CACHE PATH "Local tree-sitter source tree for the bundled build")
set (KCOV_TREE_SITTER_BASH_SOURCE_DIR "" CACHE PATH "Local tree-sitter-bash source tree for the bundled build")

set (KCOV_TREE_SITTER_URL "https://github.com/tree-sitter/tree-sitter.git")
set (KCOV_TREE_SITTER_TAG "v0.25.10")
set (KCOV_TREE_SITTER_COMMIT "da6fe9beb4f7f67beb75914ca8e0d48ae48d6406")
set (KCOV_TREE_SITTER_BASH_URL "https://github.com/tree-sitter/tree-sitter-bash.git")
set (KCOV_TREE_SITTER_BASH_TAG "v0.25.1")
set (KCOV_TREE_SITTER_BASH_COMMIT "a06c2e4415e9bc0346c6b86d401879ffb44058f7")

set (KCOV_TREE_SITTER_FOUND FALSE)
set (KCOV_TREE_SITTER_LIBRARIES "")

string (TOUPPER "${KCOV_TREE_SITTER}" _ts_mode)
if (NOT _ts_mode MATCHES "^(AUTO|SYSTEM|BUNDLED|OFF)$")
	message (FATAL_ERROR "KCOV_TREE_SITTER must be AUTO, SYSTEM, BUNDLED or OFF, not '${KCOV_TREE_SITTER}'")
endif ()

# Clone a pinned version into the build directory, unless already there
function (_kcov_fetch_tree_sitter_source name url tag commit out_var)
	set (dir "${CMAKE_BINARY_DIR}/_deps/${name}")

	if (EXISTS "${dir}/.git")
		execute_process (COMMAND git -C "${dir}" rev-parse HEAD
			OUTPUT_VARIABLE head OUTPUT_STRIP_TRAILING_WHITESPACE RESULT_VARIABLE rv ERROR_QUIET)
		if (rv EQUAL 0 AND head STREQUAL commit)
			set (${out_var} "${dir}" PARENT_SCOPE)
			return ()
		endif ()
		file (REMOVE_RECURSE "${dir}")
	endif ()

	find_program (GIT_EXECUTABLE NAMES git)
	if (NOT GIT_EXECUTABLE)
		set (${out_var} "" PARENT_SCOPE)
		return ()
	endif ()

	message (STATUS "Fetching ${name} ${tag}")
	execute_process (COMMAND "${GIT_EXECUTABLE}" -c advice.detachedHead=false clone --quiet --depth 1 --branch "${tag}" "${url}" "${dir}"
		RESULT_VARIABLE rv OUTPUT_QUIET ERROR_VARIABLE err)
	if (NOT rv EQUAL 0)
		message (STATUS "Fetching ${name} failed: ${err}")
		file (REMOVE_RECURSE "${dir}")
		set (${out_var} "" PARENT_SCOPE)
		return ()
	endif ()

	execute_process (COMMAND "${GIT_EXECUTABLE}" -C "${dir}" rev-parse HEAD
		OUTPUT_VARIABLE head OUTPUT_STRIP_TRAILING_WHITESPACE)
	if (NOT head STREQUAL commit)
		file (REMOVE_RECURSE "${dir}")
		message (FATAL_ERROR "${name} ${tag} is at commit ${head}, expected ${commit}")
	endif ()

	set (${out_var} "${dir}" PARENT_SCOPE)
endfunction ()

# System libraries
if (_ts_mode STREQUAL "AUTO" OR _ts_mode STREQUAL "SYSTEM")
	find_package (PkgConfig QUIET)
	if (PKG_CONFIG_FOUND)
		pkg_check_modules (TREE_SITTER QUIET IMPORTED_TARGET tree-sitter)
		pkg_check_modules (TREE_SITTER_BASH QUIET IMPORTED_TARGET tree-sitter-bash)
	endif ()

	if (TREE_SITTER_FOUND AND TREE_SITTER_BASH_FOUND)
		message (STATUS "Found tree-sitter ${TREE_SITTER_VERSION} and tree-sitter-bash ${TREE_SITTER_BASH_VERSION}")

		# The grammar is generated for an ABI version, which the runtime
		# library must support (e.g., tree-sitter 0.20 can't load ABI 15)
		set (_ts_compatible TRUE)
		if (NOT CMAKE_CROSSCOMPILING)
			include (CheckCSourceRuns)
			set (CMAKE_REQUIRED_INCLUDES ${TREE_SITTER_INCLUDE_DIRS} ${TREE_SITTER_BASH_INCLUDE_DIRS})
			set (CMAKE_REQUIRED_LIBRARIES ${TREE_SITTER_BASH_LINK_LIBRARIES} ${TREE_SITTER_LINK_LIBRARIES})
			check_c_source_runs ("
				#include <tree_sitter/api.h>
				const TSLanguage *tree_sitter_bash(void);
				int main(void)
				{
					TSParser *parser = ts_parser_new();
					return ts_parser_set_language(parser, tree_sitter_bash()) ? 0 : 1;
				}
				" KCOV_TREE_SITTER_SYSTEM_COMPATIBLE)
			unset (CMAKE_REQUIRED_INCLUDES)
			unset (CMAKE_REQUIRED_LIBRARIES)
			set (_ts_compatible ${KCOV_TREE_SITTER_SYSTEM_COMPATIBLE})
		endif ()

		if (_ts_compatible)
			set (KCOV_TREE_SITTER_FOUND TRUE)
			set (KCOV_TREE_SITTER_LIBRARIES PkgConfig::TREE_SITTER_BASH PkgConfig::TREE_SITTER)
		elseif (_ts_mode STREQUAL "SYSTEM")
			message (FATAL_ERROR "KCOV_TREE_SITTER=SYSTEM, but tree-sitter ${TREE_SITTER_VERSION} can't load tree-sitter-bash ${TREE_SITTER_BASH_VERSION}")
		else ()
			message (STATUS "tree-sitter ${TREE_SITTER_VERSION} can't load tree-sitter-bash ${TREE_SITTER_BASH_VERSION}, not using them")
		endif ()
	elseif (_ts_mode STREQUAL "SYSTEM")
		message (FATAL_ERROR "KCOV_TREE_SITTER=SYSTEM, but the tree-sitter and tree-sitter-bash libraries weren't found")
	endif ()
endif ()

# Bundled sources
if (NOT KCOV_TREE_SITTER_FOUND AND (_ts_mode STREQUAL "AUTO" OR _ts_mode STREQUAL "BUNDLED"))
	set (_ts_dir "${KCOV_TREE_SITTER_SOURCE_DIR}")
	set (_tsb_dir "${KCOV_TREE_SITTER_BASH_SOURCE_DIR}")

	if (NOT _ts_dir)
		_kcov_fetch_tree_sitter_source (tree-sitter "${KCOV_TREE_SITTER_URL}"
			"${KCOV_TREE_SITTER_TAG}" "${KCOV_TREE_SITTER_COMMIT}" _ts_dir)
	endif ()
	if (_ts_dir AND NOT _tsb_dir)
		_kcov_fetch_tree_sitter_source (tree-sitter-bash "${KCOV_TREE_SITTER_BASH_URL}"
			"${KCOV_TREE_SITTER_BASH_TAG}" "${KCOV_TREE_SITTER_BASH_COMMIT}" _tsb_dir)
	endif ()

	if (_ts_dir AND _tsb_dir AND EXISTS "${_ts_dir}/lib/src/lib.c" AND EXISTS "${_tsb_dir}/src/parser.c")
		message (STATUS "Using bundled tree-sitter from ${_ts_dir} and tree-sitter-bash from ${_tsb_dir}")

		add_library (kcov_tree_sitter STATIC "${_ts_dir}/lib/src/lib.c")
		target_include_directories (kcov_tree_sitter
			PUBLIC "${_ts_dir}/lib/include"
			PRIVATE "${_ts_dir}/lib/src" "${_ts_dir}/lib/src/wasm")
		target_compile_definitions (kcov_tree_sitter PRIVATE _POSIX_C_SOURCE=200112L _DEFAULT_SOURCE _DARWIN_C_SOURCE)
		set_target_properties (kcov_tree_sitter PROPERTIES C_STANDARD 11)

		set (_tsb_sources "${_tsb_dir}/src/parser.c")
		if (EXISTS "${_tsb_dir}/src/scanner.c")
			list (APPEND _tsb_sources "${_tsb_dir}/src/scanner.c")
		endif ()
		add_library (kcov_tree_sitter_bash STATIC ${_tsb_sources})
		target_include_directories (kcov_tree_sitter_bash PRIVATE "${_tsb_dir}/src")
		set_target_properties (kcov_tree_sitter_bash PROPERTIES C_STANDARD 11)
		# Generated code, not ours to fix
		target_compile_options (kcov_tree_sitter_bash PRIVATE -w)

		set (KCOV_TREE_SITTER_FOUND TRUE)
		set (KCOV_TREE_SITTER_LIBRARIES kcov_tree_sitter_bash kcov_tree_sitter)
	elseif (_ts_mode STREQUAL "BUNDLED")
		message (FATAL_ERROR "KCOV_TREE_SITTER=BUNDLED, but the tree-sitter sources aren't available. "
			"Set KCOV_TREE_SITTER_SOURCE_DIR and KCOV_TREE_SITTER_BASH_SOURCE_DIR to build offline.")
	endif ()
endif ()

if (KCOV_TREE_SITTER_FOUND)
	message (STATUS "Parsing bash scripts with tree-sitter")
else ()
	message (STATUS "Not using tree-sitter, bash scripts are parsed with the built-in parser")
endif ()
