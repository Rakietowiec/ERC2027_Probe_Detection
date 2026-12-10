@echo off
echo Create your CVAT admin account: choose a username, email (any) and password.
echo (The password is not shown while you type - that is normal.)
wsl -d Ubuntu-24.04 -e docker exec -it cvat_server bash -ic "python3 ~/manage.py createsuperuser"
pause
