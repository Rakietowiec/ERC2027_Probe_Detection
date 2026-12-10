#!/usr/bin/env bash
set -e
rm -rf ~/matlab_msgs ~/matlab_interfaces; mkdir -p ~/matlab_msgs ~/matlab_interfaces ~/Documents/MATLAB
cp -r ~/Dron_symulacja/src/px4_msgs ~/matlab_msgs/
cp -r ~/Dron_symulacja/src/drone_interfaces ~/matlab_interfaces/
for pkg in ~/matlab_msgs/px4_msgs ~/matlab_interfaces/drone_interfaces; do for f in "$pkg"/msg/*.msg "$pkg"/srv/*.srv "$pkg"/action/*.action; do [ -f "$f" ] || continue; iconv -f UTF-8 -t ASCII//TRANSLIT "$f" -o "$f.tmp" && mv "$f.tmp" "$f"; done; done
grep -rlP "[^\x00-\x7F]" --include=*.msg --include=*.srv --include=*.action ~/matlab_msgs ~/matlab_interfaces || echo "ASCII OK"
cat > ~/fastdds_udp.xml << 'EOF'
<dds xmlns="http://www.eprosima.com/XMLSchemas/fastRTPS_Profiles">
    <profiles>
        <transport_descriptors>
            <transport_descriptor>
                <transport_id>udp_transport</transport_id>
                <type>UDPv4</type>
                <sendBufferSize>4194304</sendBufferSize>
                <receiveBufferSize>4194304</receiveBufferSize>
            </transport_descriptor>
        </transport_descriptors>
        <participant profile_name="udp_participant" is_default_profile="true">
            <rtps>
                <userTransports>
                    <transport_id>udp_transport</transport_id>
                </userTransports>
                <useBuiltinTransports>false</useBuiltinTransports>
            </rtps>
        </participant>
    </profiles>
</dds>
EOF
cat > ~/Documents/MATLAB/startup.m << 'EOF'
% KNR drone sim: runs at every MATLAB start
home = getenv('HOME');
addpath(fullfile(home, 'matlab_msgs/matlab_msg_gen_R2026a/glnxa64/install/m'));
addpath(fullfile(home, 'matlab_interfaces/matlab_msg_gen_R2026a/glnxa64/install/m'));
addpath(fullfile(home, 'ERC2027_Probe_Detection/matlab'), '-end');
addpath(fullfile(home, 'ERC2027_Probe_Detection/matlab/probes_v2'), '-end');
setenv('FASTRTPS_DEFAULT_PROFILES_FILE', fullfile(home, 'fastdds_udp.xml'));
setenv('ROS_DOMAIN_ID', '0');
EOF
grep -q "MATLAB/R2026a/bin" ~/.bashrc || echo 'export PATH="$HOME/MATLAB/R2026a/bin:$PATH"' >> ~/.bashrc
echo "--- startup.m"; cat ~/Documents/MATLAB/startup.m; echo "=== DONE OK"
