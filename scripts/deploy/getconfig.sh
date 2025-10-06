#!/bin/bash
#
mkdir ~/.kube
cd ~/.kube
sudo cp /etc/kubernetes/admin.conf ./config
sudo chown jaist-lab:jaist-lab config
ls -l