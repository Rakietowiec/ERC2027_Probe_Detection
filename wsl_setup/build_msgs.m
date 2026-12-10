pyenv('Version', '/usr/bin/python3.10');
disp(pyenv)
home = getenv('HOME');
ros2genmsg(fullfile(home, 'matlab_msgs'));
ros2genmsg(fullfile(home, 'matlab_interfaces'));
disp('=== BUILD DONE')
