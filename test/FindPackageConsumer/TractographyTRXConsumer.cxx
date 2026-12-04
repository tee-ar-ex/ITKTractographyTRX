/*=========================================================================
 *
 *  Copyright NumFOCUS
 *
 *  Licensed under the Apache License, Version 2.0 (the "License");
 *  you may not use this file except in compliance with the License.
 *  You may obtain a copy of the License at
 *
 *         https://www.apache.org/licenses/LICENSE-2.0.txt
 *
 *  Unless required by applicable law or agreed to in writing, software
 *  distributed under the License is distributed on an "AS IS" BASIS,
 *  WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 *  See the License for the specific language governing permissions and
 *  limitations under the License.
 *
 *=========================================================================*/

// Downstream consumer of an installed (or build-tree) ITK with the
// TractographyTRX module. Writes a compressed TRX file through the ITK API,
// then reads it back through both the ITK API and trx-cpp directly, so that
// the ITK, trx-cpp, libzip and zlib link dependencies are all exercised.

#include "itkTrxFileReader.h"
#include "itkTrxStreamWriter.h"
#include "itkTrxStreamlineData.h"

#include <trx/trx.h>

#include <cstdlib>
#include <exception>
#include <iostream>
#include <string>

int
main(int argc, char * argv[])
{
  if (argc < 2)
  {
    std::cerr << "Usage: " << argv[0] << " output.trx" << std::endl;
    return EXIT_FAILURE;
  }
  const std::string path = argv[1];

  try
  {
    itk::TrxStreamWriter::MatrixType voxelToRas;
    voxelToRas.SetIdentity();
    itk::TrxStreamWriter::DimensionsType dims;
    dims.Fill(10);

    auto writer = itk::TrxStreamWriter::New();
    writer->SetFileName(path);
    writer->SetUseCompression(true);
    writer->SetVoxelToRasMatrix(voxelToRas);
    writer->SetDimensions(dims);

    itk::TrxStreamWriter::StreamlineType streamline;
    for (unsigned int i = 0; i < 3; ++i)
    {
      itk::TrxStreamWriter::PointType point;
      point.Fill(static_cast<double>(i));
      streamline.push_back(point);
    }
    writer->PushStreamline(streamline);
    streamline.pop_back();
    writer->PushStreamline(streamline);
    writer->Finalize();

    auto reader = itk::TrxFileReader::New();
    reader->SetFileName(path);
    reader->Update();
    const auto * data = reader->GetOutput();
    if (data->GetNumberOfStreamlines() != 2 || data->GetNumberOfVertices() != 5)
    {
      std::cerr << "ITK reader: unexpected counts: streamlines=" << data->GetNumberOfStreamlines()
                << " vertices=" << data->GetNumberOfVertices() << std::endl;
      return EXIT_FAILURE;
    }

    auto trxFile = trx::load_any(path);
    if (trxFile.num_streamlines() != 2 || trxFile.num_vertices() != 5)
    {
      std::cerr << "trx-cpp: unexpected counts: streamlines=" << trxFile.num_streamlines()
                << " vertices=" << trxFile.num_vertices() << std::endl;
      return EXIT_FAILURE;
    }
    trxFile.close();
  }
  catch (const std::exception & e)
  {
    std::cerr << "Exception: " << e.what() << std::endl;
    return EXIT_FAILURE;
  }

  std::cout << "TractographyTRX consumer OK" << std::endl;
  return EXIT_SUCCESS;
}
