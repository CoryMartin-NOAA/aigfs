#PBS -N aigfs_forecast
#PBS -j oe
#PBS -S /bin/bash
#PBS -q dev
#PBS -l walltime=01:30:00
#PBS -A GFS-DEV
#PBS -l place=vscatter:exclhost,select=1:ncpus=128
#PBS -l debug=true

# Set the below via env variables
export DATAROOT=${DATAROOT:-/lfs/h2/emc/da/noscrub/cory.r.martin/aigfs/test}
export PDy="20250205"
export PDY=${PDY:-$(date +%Y%m%d)}
export cyc=${cyc:-00}
export gDUMP=${gDUMP:-"gdas"}
export COMROOT_IN=${COMROOT_IN:-/lfs/h2/emc/da/noscrub/cory.r.martin/aigfs/prod/}
export COMROOT_OUT=${COMROOT_OUT:-/lfs/h2/emc/da/noscrub/cory.r.martin/aigfs/com/prod_ic}

export HOMEaigfs=/lfs/h2/emc/da/noscrub/cory.r.martin/aigfs/prod_pkg

source $HOMEaigfs/versions/run.ver

module load prod_envir
module load prod_util
module load intel/${intel_ver:?}
module load wgrib2/${wgrib2_ver:?}
module load libjpeg-turbo/${libjpeg_turbo_ver:?}

source ${HOMEaigfs}/venv/bin/activate

module list

### create working directory
export jobid=${jobid:-$PBS_JOBID}
export DATA=${DATA:-${DATAROOT:?}/${jobid:?}}
mkdir -p $DATA
cd $DATA

# Create directories to store gfs inputs and final output
mkdir -p data output

# set variables
export cycle=${cycle:-t${cyc}z}
export curr_PDYHH=${PDY}${cyc}
export m1_PDYHH=$($NDATE -6 $curr_PDYHH)
export m2_PDYHH=$($NDATE -12 $curr_PDYHH)
echo "Current state: $curr_PDYHH"
echo "6 hours earlier state: $m1_PDYHH"
echo "12 hours earlier state: $m2_PDYHH"
export m1_PDY=${m1_PDYHH:0:8} # first 8 characters
export m1_cyc=${m1_PDYHH: -2} # last 2 characters
echo "m1_PDY $m1_PDY"
echo "m1_cyc $m1_cyc"
export m2_PDY=${m2_PDYHH:0:8}
export m2_cyc=${m2_PDYHH: -2}
echo "m2_PDY $m2_PDY"
echo "m2_cyc $m2_cyc"

# Set up parent directory and all sub-directories for current model
export FIXaigfs=${HOMEaigfs}/fix
export USHaigfs=${HOMEaigfs}/ush
export SETEVENTSH=${USHaigfs}/set_event.sh

# Variables used in com directory organization
export NET=${NET:-aigfs}
export RUN=${RUN:-aigfs}

# Locations of incoming data
#export COMINgfs=${COMINgfs:-$(compath.py ${envir}/gfs/${gfs_ver})}/gfs.$PDY/$cyc/atmos
#export COMINgfsm1=${COMINgfsm1:-$(compath.py  ${envir}/gfs/${gfs_ver})}/gfs.$m1_PDY/$m1_cyc/atmos
#export COMINgfsm2=${COMINNgfsm2:-$(compath.py ${envir}/gfs/${gfs_ver})}/gfs.$m2_PDY/$m2_cyc/atmos
export COMINgfs=${COMINgfs:-$COMROOT_IN/$gDUMP.$PDY/$cyc/atmos}
export COMINgfsm1=${COMINgfsm1:-$COMROOT_IN/$gDUMP.$m1_PDY/$m1_cyc/atmos}
export COMINgfsm2=${COMINNgfsm2:-$COMROOT_IN/$gDUMP.$m2_PDY/$m2_cyc/atmos}

# Locations of outgoing data
export COMOUT=${COMOUT:-$COMROOT_OUT/$RUN.$PDY/${cyc}/}

# Create output directories
mkdir -p $COMOUT

### copy files, generate ICs
# Wait for up to 15 minutes to find the latest GFS 6-h forecast
target=$COMINgfs/${gDUMP}.t${cyc}z.pgrb2.0p25.f000
n_tries=30
for counter in $( seq 1 1 $n_tries ); do
    if [[ -e "$target" ]]; then
        echo "Required file found: $target"
        sleep 30
        break
    elif [[ $counter -eq $n_tries ]]; then
        echo "Required file not found after $counter tries: $target"
        export err=1; err_chk
    fi

    sleep 30
done

# copy data in
cpreq $COMINgfsm2/${gDUMP}.t${m2_cyc}z.pgrb2.0p25.f006 $DATA/data/gfs.t${m2_cyc}z.pgrb2.0p25.f006
cpreq $COMINgfsm1/${gDUMP}.t${m1_cyc}z.pgrb2.0p25.f000 $DATA/data/gfs.t${m1_cyc}z.pgrb2.0p25.f000
cpreq $COMINgfsm1/${gDUMP}.t${m1_cyc}z.pgrb2.0p25.f006 $DATA/data/gfs.t${m1_cyc}z.pgrb2.0p25.f006
cpreq $COMINgfs/${gDUMP}.t${cyc}z.pgrb2.0p25.f000 $DATA/data/gfs.t${cyc}z.pgrb2.0p25.f000
ls -l $DATA/data/

# run gfs_utility script to create graphcast input
$USHaigfs/gen_aigfs_ics.py "$m2_PDYHH" "$curr_PDYHH" -o output
export err=$?; err_chk

cpfs output/aigfs.t${cyc}z.ic.nc $COMOUT
cpfs output/aigfs.t${cyc}z.ic.nc ${DATA}/data/aigfs.${cycle}.ic.nc
ls -l $DATA/data/

# run graphcast forecast
$USHaigfs/run_graphcast.py \
	-n aigfs \
	-i ${DATA}/data/aigfs.${cycle}.ic.nc \
	-o ${DATA}/output \
	-w $FIXaigfs \
	-l 64
export err=$?; err_chk

## copy output to final directory
for prod in pres sfc; do
  file=aigfs.${cycle}.${prod}.f${fh}.grib2
  
  echo "[$(date)]: Opening GRIB2 file"
  wgrib2 -s ${DATA}/output/${file} > ${DATA}/output/${file}.idx
  export err=$?; err_chk
  echo "[$(date)]: Index file created successfully"

  cpfs ${DATA}/output/${file} ${COMOUT}
  cpfs ${DATA}/output/${file}.idx ${COMOUT}
done

echo "$0 completed normally"
