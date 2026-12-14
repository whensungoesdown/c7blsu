#!/bin/bash
echo clean tests
echo

cd test1_store
echo "test1_store"
./clean.sh
echo ""
cd ..


cd test2_load
echo "test2_load"
./clean.sh
echo ""
cd ..



cd test3_stb
echo "test3_stb"
./clean.sh
echo ""
cd ..

cd test4_stb_err
echo "test4_stb_err"
./clean.sh
echo ""
cd ..

