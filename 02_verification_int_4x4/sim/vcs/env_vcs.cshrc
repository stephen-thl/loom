# VCS + Verdi environment (tcsh). Edit the paths and the license server for
# your own installation, then: source env_vcs.cshrc

setenv VCS_HOME   <path-to-vcs>              # e.g. /opt/synopsys/vcs/<version>
setenv VERDI_HOME <path-to-verdi>            # e.g. /opt/synopsys/verdi/<version>

setenv PATH ${VCS_HOME}/bin:${VERDI_HOME}/bin:${PATH}

setenv LM_LICENSE_FILE      <port>@<license-server>
setenv SNPSLMD_LICENSE_FILE <port>@<license-server>

# Verdi FSDB dumper (PLI) for VCS
if ($?LD_LIBRARY_PATH) then
    setenv LD_LIBRARY_PATH ${VERDI_HOME}/share/PLI/VCS/linux64:${LD_LIBRARY_PATH}
else
    setenv LD_LIBRARY_PATH ${VERDI_HOME}/share/PLI/VCS/linux64
endif
