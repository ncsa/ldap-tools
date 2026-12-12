#!/usr/bin/bash

INSTALL_DIR='___INSTALL_DIR___'
. "${INSTALL_DIR}"/lib/ds_lib.sh

JQ="${INSTALL_DIR}"/bin/jq

# usage: dsconf [-v] [-j] instance backend index get [-h] --attr ATTR be_name
#
# usage: dsconf [-v] [-j] instance backend index set [-h] --attr ATTR
# [--add-type ADD_TYPE] [--del-type DEL_TYPE] [--add-mr ADD_MR] [--del-mr
# DEL_MR] [--reindex] be_name

types_for_gidnumber=( eq pres sub )
types_for_uidnumber=( eq pres sub )
types_for_sudoHost=( eq pres )


ls_attr_names() {
  for varname in "${!types_for_@}"; do
    attr_name="${varname#types_for_}"
    echo "${attr_name}"
  done
}

ls_index_types_for_attr() {
  local _attr_name
  _attr_name="${1}"
  _dsconf -j backend index get --attr "${_attr_name}" userroot \
  | "${JQ}" -r '.items[0].attrs.nsindextype[]' \
  | sort
}


get_index_types_for_attr() {
  local _attr_name
  _attr_name="${1}"
  declare -n vals="types_for_${_attr_name}"
  for v in "${vals[@]}"; do
    echo $v
  done \
  | sort
}


check_index_types_for_attr() {
  # echo "Current vals for ${name}"
  # ls_index_types_for_attr "${name}"
  # echo "Expected vals for ${name}"
  # get_index_types_for_attr "${name}"
  diff -y \
    <( ls_index_types_for_attr "${name}" ) \
    <( get_index_types_for_attr "${name}" )
}



# configure_memberof() {
#   _dsconf plugin memberof \
#     set --groupattr=uniqueMember

#   _dsconf plugin memberof \
#     enable

#   if [[ "${DS_DB_LIB}" == 'bdb' ]] ; then
#     cat <<ENDHERE | _ldapmodify
# dn: cn=MemberOf Plugin,cn=plugins,cn=config
# changetype: modify
# replace: memberOfDeferredUpdate
# memberOfDeferredUpdate: on
# ENDHERE
#   fi

#   # check with
#   # _dsconf plugin list | grep -i memberof
#   _dsconf plugin memberof status
#   _dsconf plugin memberof show
# }


###
# MAIN
###

for name in $(ls_attr_names); do
  echo "CHECKING INDEX ON ${name}"
  check_index_types_for_attr "${name}" && echo "OKAY" || echo "Oh NONO"
  echo
done
