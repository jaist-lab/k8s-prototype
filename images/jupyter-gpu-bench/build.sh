#!/bin/bash

echo "Starting build process..."
echo "-----------------------------------"  

# Build the Docker image
docker build -t jupyter-gpu-bench:latest .
echo "Build completed."
echo "Pushing to private registry..."
echo "-----------------------------------"

# Tag the image for the private registry
docker tag jupyter-gpu-bench:latest 172.16.100.13:5000/jupyter-gpu-bench:latest
echo "Tagging completed."
echo "-----------------------------------"      

# Push the image to the private registry
docker push 172.16.100.13:5000/jupyter-gpu-bench:latest
echo "Pushing completed."
echo "-----------------------------------"
echo "All tasks completed."
