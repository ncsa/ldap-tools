#!/usr/bin/bash

INSTALL_DIR='___INSTALL_DIR___'
. "${INSTALL_DIR}"/lib/ds_lib.sh

PRG=$( basename $0 )
MAX_SIZE=5120 #size in MB
MAX_AGE=28 #days, files older will be deleted


too_big() {
  [[ $DEBUG -eq $YES ]] && set -x
  local _current_size _diff_size _max_KB
  _max_KB=$( bc <<< "${MAX_SIZE} * 1024" )
  _current_size=$( du -s "${DIR_TO_CLEAN}"/ | head -1 | awk '{print $1}' )
  _diff_size=$( bc <<< "${_current_size} - ${_max_KB}" )
  [[ ${_diff_size} -gt 0 ]]
}


files_remain() {
  [[ $DEBUG -eq $YES ]] && set -x
  local _num_files
  _num_files=$( ls -1 "${DIR_TO_CLEAN}"/ | wc -l )
  [[ ${_num_files} -gt 0 ]]
}


rm_old_files() {
  # delete all files older than MAX_AGE
  [[ $DEBUG -eq $YES ]] && set -x
  find "${DIR_TO_CLEAN}"/ -type f -mtime +"${MAX_AGE}" -delete
}


cleanup_big_files() {
  # a big file is >= (MAX_SIZE / 64)
  [[ $DEBUG -eq $YES ]] && set -x
  local _counter _mmin _max_mb _max_bytes
  _max_mb=$( bc <<< "$MAX_SIZE / 64" )
  [[ "$_max_mb" -gt 0 ]] || _max_mb=1
  _max_bytes=$( bc <<< "$_max_mb * 1024 * 1024" )
  _counter="${MAX_AGE}"
  while too_big ; do
    [[ ${_counter} -lt 0 ]] && break
    _mmin=$( bc <<< "${_counter} * 1440" )
    for glob in "${_name_globs}" ; do
      find "${DIR_TO_CLEAN}"/ -type f -size +"${_max_bytes}"c -mmin +${_mmin} -delete
    done
    _counter=$( bc <<< "${_counter} - 1" )
done
}


cleanup_anything() {
  [[ $DEBUG -eq $YES ]] && set -x
  local _counter _mmin
  _counter=${MAX_AGE}
  while too_big && files_remain ; do
    [[ ${_counter} -lt 0 ]] && die "removed all files but size still too big"
    _mmin=$( bc <<< "${_counter} * 1440" )
    find "${DIR_TO_CLEAN}"/ -type f -mmin +${_mmin} -delete
    _counter=$( bc <<< "${_counter} - 1" )
  done
}


print_usage() {
  cat <<ENDHERE
  ${PRG} Clean old files from a dir to keep it below a specified size
  Synopsis
    "${PRG}" [OPTIONS] </path/to/directory>
  Options:
    -h|--help Print this help message
    -s|--size MAX_SIZE
              Trim files until directory usage is below MAX_SIZE (MB)
              Default = '$MAX_SIZE' MB
    -d|--days MAX_AGE
              Delete all files with mtime older than MAX_AGE days.
              Default = '$MAX_AGE' days.
ENDHERE
}


###
# MAIN
###

ENDWHILE=0
while [[ $# -gt 0 ]] && [[ $ENDWHILE -eq 0 ]] ; do
  case $1 in
    -h|--help)
        print_usage
        exit 0
        ;;
    -s|--size)
        MAX_SIZE="$2"
        shift
        ;;
    -d|--days)
        MAX_AGE="$2"
        shift
        ;;
    --)
        ENDWHILE=1
        ;;
    -*)
        echo "Invalid option '$1'"
        exit 1
        ;;
     *)
        ENDWHILE=1
        break
        ;;
  esac
  shift
done

DIR_TO_CLEAN=$( readlink -e "$1" )
[[ -d "${DIR_TO_CLEAN}" ]] || die "Invalid directory '${DIR_TO_CLEAN}'"

rm_old_files

cleanup_big_files

cleanup_anything
