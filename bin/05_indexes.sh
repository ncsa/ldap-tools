#!/usr/bin/bash

INSTALL_DIR='___INSTALL_DIR___'
. "${INSTALL_DIR}"/lib/ds_lib.sh

#DEBUG=$YES
DEBUG=$NO

###
# Add new arrays here for other indexes
# Format is "types_for_" prefix, then the attribute name to be indexed
# The array values should be the types applied to the index
###
types_for_gidnumber=( eq pres sub )
types_for_uidnumber=( eq pres sub )
###
# END USER CHANGES
###


ls_attr_names() {
  for varname in "${!types_for_@}"; do
    attr_name="${varname#types_for_}"
    echo "${attr_name}"
  done
}


actual_index_types_for_attr() {
  # list the index types that applied to attr on the live system
  local _attr_name
  _attr_name="${1}"
  _dsconf -j backend index get --attr "${_attr_name}" userroot \
  | "${JQ}" -r '.items[0].attrs.nsindextype[]' \
  | sort
}


expected_index_types_for_attr() {
  # get the expected index types for attr
  local _attr_name
  _attr_name="${1}"
  declare -n vals="types_for_${_attr_name}"
  for v in "${vals[@]}"; do
    echo $v
  done \
  | sort
}


set_complement() {
  # return elements that are unique to A
  typeset -n A="${1}"
  typeset -n B="${2}"
  comm -23 \
    <( echo "${A[@]}" | tr ' ' '\n' | sort ) \
    <( echo "${B[@]}" | tr ' ' '\n' | sort )
}


check_index_types_for_attr() {
  # Create cmdline parameters for any operations that need to be applied
  # to the index passed to _name
  local _name _expected _actual _to_be_added _to_be_deleted
  _name="${1}"
  _expected=( $( expected_index_types_for_attr "${_name}" ) )
  # echo "  EXPECTED: '${_expected[@]}'"
  _actual=( $( actual_index_types_for_attr "${_name}" ) )
  # echo "  ACTUAL: '${_actual[@]}'"
  _to_be_added=( $( set_complement _expected _actual ) )
  _to_be_deleted=( $( set_complement _actual _expected ) )
  for elem in "${_to_be_added[@]}"; do
    echo "--add-type ${elem}"
  done
  for elem in "${_to_be_deleted[@]}"; do
    echo "--del-type ${elem}"
  done
}


update_index_types_for_attr() {
  local _attr_name _params
  _attr_name="${1}"
  shift
  _params=("${@}")
  _dsconf backend index set \
    --attr "${_attr_name}" \
    "${_params[@]}" \
    --reindex \
    userroot
}


###
# MAIN
###

for name in $(ls_attr_names); do
  echo "CHECKING INDEX ON ${name}"
  change_params=( $( check_index_types_for_attr "${name}" ) )
  if [[ ${#change_params[@]} -gt 0 ]] ; then
    echo "  CHANGES NEEDED:"
    echo "    ${change_params[@]}"
    update_index_types_for_attr "${name}" "${change_params[@]}"
    # now check again to verify changes were applied
    verify_changes=( $( check_index_types_for_attr "${name}" ) )
    if [[ ${#verify_changes[@]} -gt 0 ]] ; then
      die "Changes FAILED for '${name}': missing '${verify_changes[@]}'"
    else
      success "Changes were successful"
    fi
  else
    success "Index matches for attribute '${name}'"
  fi
done
