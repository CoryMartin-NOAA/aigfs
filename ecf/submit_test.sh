#PBS -N aigfs_forecast_%CYC%
#PBS -j oe
#PBS -S /bin/bash
#PBS -q dev
#PBS -l walltime=01:30:00
#PBS -A GFS-DEV
#PBS -l place=vscatter:exclhost,select=1:ncpus=128
#PBS -l debug=true

export HOMEaigfs=/lfs/h2/emc/da/noscrub/cory.r.martin/aigfs/prod_pkg

source $HOMEaigfs/versions/run.ver

module load intel/${intel_ver:?}
module load wgrib2/${wgrib2_ver:?}
module load libjpeg-turbo/${libjpeg_turbo_ver:?}

source ${HOMEaigfs}/venv/bin/activate

module list

### create working directory


### copy files, generate ICs



### run model



## copy output to final directory
