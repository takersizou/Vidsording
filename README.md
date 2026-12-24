# Vidsording

## Requirements

- ffmpeg
- pulseaudio-utils

<!--
- Linux (Almalinux):
	Activar repositorio EPEL: `sudo dnf install epel-release`
	Instalar RPM Fusion (free): `sudo dnf install --nogpgcheck https://mirrors.rpmfusion.org/free/el/rpmfusion-free-release-$(rpm -E %rhel).noarch.rpm`
	Instalar RPM Fusion (nonfree): `sudo dnf install --nogpgcheck https://mirrors.rpmfusion.org/nonfree/el/rpmfusion-nonfree-release-$(rpm -E %rhel).noarch.rpm`
	Instalar ffmpeg: `sudo dnf install ffmpeg ffmpeg-devel`
-->

> On Windows:
>   - Install chocolatey with admin privileges on powershell
>   - With Admin privileges install `choco install ffmpeg`
>   - Install [VB-CABLE software](https://vb-audio.com/Cable/)
>   - Settings -> Sound -> Change the output to 'CABLE Input (VB-Audio Virtual Cable)'
>   - Control Panel -> Sound -> Recording tab -> Cable Output -> Properties -> Listen Tab -> Activate Listen to this device (Choosing the playback device ex. speakers) -> Apply
>   - Exec the file .bat to record on windows

<!--
## Instalar PulseAudio-utils (únicamente en caso de estar usando PipeWire)

- Linux (AlmaLinux):
	Instalar: `sudo dnf install pulseaudio-utils`
-->

## Install

- Run ```install.sh```

## Usage

- List audio/mic sources

#### on Linux:

```pactl list short sources``` copy and paste the audio and mic sources in the ```.sourcesdotrec.txt``` file saved in your root folder

#### on Windows:

```ffmpeg -list_devices true -f dshow -i dummy```

> For Windows with VB-CABLE software it only needs to add the mic source to the ```.sourcedotrec.txt``` file saved in your root folder

> You can check out the original project on [dotrec](https://github.com/takersizou/leiscripts/tree/main/scripts/dotrec)
