#!/bin/bash

# Compile Native Tests
echo "Compiling Native Tests..."
g++ -o native_tests native_tests.cpp

if [ $? -ne 0 ]; then
    echo "Compilation Failed!"
    exit 1
fi

# Run Tests
echo "Running Tests..."
./native_tests

# Run with Valgrind (if installed)
if command -v valgrind &> /dev/null; then
    echo "Running Valgrind Memory Check..."
    valgrind --leak-check=full --error-exitcode=1 ./native_tests
else
    echo "Valgrind not found. Skipping memory check."
fi
