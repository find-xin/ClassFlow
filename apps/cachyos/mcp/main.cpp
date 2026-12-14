#include "core/storage/LocalDatabase.h"
#include "mcp/handlers/MCPHandlers.h"
#include "mcp/transport/MCPServer.h"

#include <iostream>
#include <string>
#include <vector>

int main(int argc, char* argv[]) {
    std::vector<std::string> args;
    args.reserve(static_cast<size_t>(argc));
    for (int i = 0; i < argc; ++i) {
        args.emplace_back(argv[i] ? argv[i] : "");
    }

    classflow::LocalDatabase db;
    classflow::mcp::MCPHandlers handlers(db, true);
    classflow::mcp::MCPServer server(std::move(handlers));
    return server.runCli(args, std::cin, std::cout, std::cerr);
}
