#!/bin/bash

# consolidate-project.sh
# Consolidates all project files into a single output file with tree structure and metadata

set -euo pipefail

# Default values
OUTPUT_FILE="consolidated-output.txt"
TARGET_DIR="."
SHOW_HIDDEN=false
MAX_FILE_SIZE=$((1024 * 1024))  # 1MB default limit

# Function to display usage
usage() {
    cat << EOF
Usage: $0 [OPTIONS] [DIRECTORY]

Consolidates all files in a directory into a single output file with tree structure and metadata.

OPTIONS:
    -o, --output FILE       Output file name (default: consolidated-output.txt)
    -a, --all              Include hidden files and directories
    -s, --max-size SIZE    Maximum file size to include in bytes (default: 1048576 = 1MB)
    -h, --help             Display this help message

DIRECTORY:
    Target directory to consolidate (default: current directory)

EXAMPLES:
    $0                                    # Consolidate current directory
    $0 -o project.txt ~/src/myproject    # Consolidate specific directory
    $0 -a -s 2097152                     # Include hidden files, 2MB size limit

EOF
}

# Function to check if file is binary
is_binary() {
    local file="$1"
    # Use file command to detect binary files
    if file "$file" | grep -q "text\|empty\|JSON\|XML\|HTML\|CSS\|JavaScript\|shell script\|Python script"; then
        return 1  # Not binary (is text)
    else
        return 0  # Is binary
    fi
}

# Function to format file size
format_size() {
    local size=$1
    if [ "$size" -lt 1024 ]; then
        echo "${size}B"
    elif [ "$size" -lt 1048576 ]; then
        echo "$((size / 1024))KB"
    else
        echo "$((size / 1048576))MB"
    fi
}

# Function to get file metadata
get_file_metadata() {
    local file="$1"
    local size permissions modified owner
    
    if [ -f "$file" ]; then
        size=$(stat -c%s "$file" 2>/dev/null || echo "0")
        permissions=$(stat -c%a "$file" 2>/dev/null || echo "unknown")
        modified=$(stat -c%y "$file" 2>/dev/null || echo "unknown")
        owner=$(stat -c%U:%G "$file" 2>/dev/null || echo "unknown")
        
        echo "Size: $(format_size "$size") | Permissions: $permissions | Modified: $modified | Owner: $owner"
    fi
}

# Function to process files recursively
process_files() {
    local dir="$1"
    local indent="$2"
    
    # Find command options
    local find_opts=()
    if [ "$SHOW_HIDDEN" = false ]; then
        find_opts+=(-not -path '*/.*')
    fi
    
    # Process files and directories
    while IFS= read -r -d '' item; do
        local relative_path="${item#$TARGET_DIR/}"
        [ "$relative_path" = "$TARGET_DIR" ] && relative_path="."
        
        if [ -d "$item" ]; then
            echo "${indent}📁 $relative_path/"
        elif [ -f "$item" ]; then
            local file_size
            file_size=$(stat -c%s "$item" 2>/dev/null || echo "0")
            
            echo "${indent}📄 $relative_path"
            echo "${indent}   $(get_file_metadata "$item")"
            
            # Check if file should be included based on size
            if [ "$file_size" -gt "$MAX_FILE_SIZE" ]; then
                echo "${indent}   ⚠️  File too large ($(format_size "$file_size")) - skipping content"
                echo ""
                continue
            fi
            
            # Check if file is binary
            if is_binary "$item"; then
                echo "${indent}   ⚠️  Binary file detected - skipping content"
                echo ""
                continue
            fi
            
            # Output file content
            echo "${indent}   Content:"
            echo "${indent}   ${'─' repeated 50 times}"
            
            if [ -r "$item" ]; then
                # Add line numbers and indent to file content
                nl -ba "$item" 2>/dev/null | sed "s/^/${indent}   /" || {
                    echo "${indent}   ⚠️  Could not read file content"
                }
            else
                echo "${indent}   ⚠️  File not readable"
            fi
            
            echo "${indent}   ${'─' repeated 50 times}"
            echo ""
        fi
    done < <(find "$dir" "${find_opts[@]}" -print0 2>/dev/null | sort -z)
}

# Parse command line arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        -o|--output)
            OUTPUT_FILE="$2"
            shift 2
            ;;
        -a|--all)
            SHOW_HIDDEN=true
            shift
            ;;
        -s|--max-size)
            MAX_FILE_SIZE="$2"
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        -*)
            echo "Unknown option: $1" >&2
            usage >&2
            exit 1
            ;;
        *)
            TARGET_DIR="$1"
            shift
            ;;
    esac
done

# Validate target directory
if [ ! -d "$TARGET_DIR" ]; then
    echo "Error: Directory '$TARGET_DIR' does not exist." >&2
    exit 1
fi

# Convert to absolute path
TARGET_DIR=$(realpath "$TARGET_DIR")

echo "Consolidating project: $TARGET_DIR"
echo "Output file: $OUTPUT_FILE"
echo "Max file size: $(format_size $MAX_FILE_SIZE)"
echo "Include hidden files: $SHOW_HIDDEN"
echo ""

# Start generating output file
{
    echo "=============================================================================="
    echo "PROJECT CONSOLIDATION REPORT"
    echo "=============================================================================="
    echo "Generated: $(date)"
    echo "Host: $(hostname)"
    echo "User: $(whoami)"
    echo "Working Directory: $(pwd)"
    echo "Target Directory: $TARGET_DIR"
    echo "Max File Size: $(format_size $MAX_FILE_SIZE)"
    echo "Include Hidden Files: $SHOW_HIDDEN"
    echo "=============================================================================="
    echo ""
    
    # Generate tree structure first
    echo "📊 DIRECTORY TREE STRUCTURE"
    echo "=============================================================================="
    if command -v tree >/dev/null 2>&1; then
        if [ "$SHOW_HIDDEN" = true ]; then
            tree -a "$TARGET_DIR"
        else
            tree "$TARGET_DIR"
        fi
    else
        echo "⚠️  'tree' command not available, generating basic structure:"
        find "$TARGET_DIR" -type f | sort
    fi
    echo ""
    echo "=============================================================================="
    echo ""
    
    # Project statistics
    echo "📈 PROJECT STATISTICS"
    echo "=============================================================================="
    local total_files total_dirs total_size
    total_files=$(find "$TARGET_DIR" -type f | wc -l)
    total_dirs=$(find "$TARGET_DIR" -type d | wc -l)
    total_size=$(find "$TARGET_DIR" -type f -exec stat -c%s {} \; 2>/dev/null | awk '{sum+=$1} END {print sum+0}')
    
    echo "Total Files: $total_files"
    echo "Total Directories: $total_dirs"
    echo "Total Size: $(format_size $total_size)"
    
    if command -v git >/dev/null 2>&1 && [ -d "$TARGET_DIR/.git" ]; then
        echo ""
        echo "📋 GIT INFORMATION"
        echo "Current Branch: $(cd "$TARGET_DIR" && git branch --show-current 2>/dev/null || echo 'N/A')"
        echo "Last Commit: $(cd "$TARGET_DIR" && git log -1 --format="%h - %s (%cr)" 2>/dev/null || echo 'N/A')"
        echo "Repository URL: $(cd "$TARGET_DIR" && git config --get remote.origin.url 2>/dev/null || echo 'N/A')"
    fi
    
    echo "=============================================================================="
    echo ""
    
    # File contents section
    echo "📄 FILE CONTENTS"
    echo "=============================================================================="
    
    process_files "$TARGET_DIR" ""
    
    echo ""
    echo "=============================================================================="
    echo "END OF CONSOLIDATION REPORT"
    echo "Generated: $(date)"
    echo "=============================================================================="
    
} > "$OUTPUT_FILE"

echo "✅ Consolidation complete!"
echo "Output written to: $OUTPUT_FILE"
echo "File size: $(format_size $(stat -c%s "$OUTPUT_FILE" 2>/dev/null || echo "0"))"

