// Flow Canvas Hook - Simple drag-and-drop workflow canvas
// This is a simplified implementation. For production, consider integrating React Flow

const FlowCanvas = {
  mounted() {
    this.nodes = JSON.parse(this.el.dataset.nodes || '[]')
    this.edges = JSON.parse(this.el.dataset.edges || '[]')
    this.selectedNode = null
    this.dragging = null
    this.offset = { x: 0, y: 0 }
    this.viewOffset = { x: 0, y: 0 }
    this.scale = 1

    this.render()
    this.setupEventListeners()

    // Handle events from LiveView
    this.handleEvent("node_added", ({ node }) => {
      this.nodes.push(node)
      this.render()
    })

    this.handleEvent("node_deleted", ({ id }) => {
      this.nodes = this.nodes.filter(n => n.id !== id)
      this.edges = this.edges.filter(e => e.source !== id && e.target !== id)
      this.render()
    })
  },

  setupEventListeners() {
    // Drop zone for new nodes
    this.el.addEventListener('dragover', (e) => {
      e.preventDefault()
      e.dataTransfer.dropEffect = 'copy'
    })

    this.el.addEventListener('drop', (e) => {
      e.preventDefault()
      const nodeType = e.dataTransfer.getData('application/node-type')
      if (nodeType) {
        const rect = this.el.getBoundingClientRect()
        const position = {
          x: (e.clientX - rect.left - this.viewOffset.x) / this.scale,
          y: (e.clientY - rect.top - this.viewOffset.y) / this.scale
        }
        this.pushEvent("add_node", { type: nodeType, position })
      }
    })

    // Click handler for node selection
    this.el.addEventListener('click', (e) => {
      const nodeEl = e.target.closest('.flow-node')
      if (nodeEl) {
        this.selectNode(nodeEl.dataset.id)
      } else if (e.target === this.el || e.target.classList.contains('flow-canvas-inner')) {
        this.selectNode(null)
      }
    })

    // Mouse events for dragging nodes
    this.el.addEventListener('mousedown', (e) => {
      const nodeEl = e.target.closest('.flow-node')
      if (nodeEl && !e.target.closest('.flow-node-handle')) {
        this.startDrag(nodeEl, e)
      }
    })

    document.addEventListener('mousemove', (e) => {
      if (this.dragging) {
        this.drag(e)
      }
    })

    document.addEventListener('mouseup', () => {
      if (this.dragging) {
        this.endDrag()
      }
    })

    // Connection handling
    this.el.addEventListener('mousedown', (e) => {
      const handle = e.target.closest('.flow-node-handle')
      if (handle) {
        this.startConnection(handle, e)
      }
    })
  },

  startDrag(nodeEl, e) {
    this.dragging = {
      nodeId: nodeEl.dataset.id,
      element: nodeEl,
      startX: e.clientX,
      startY: e.clientY,
      originalX: parseFloat(nodeEl.style.left),
      originalY: parseFloat(nodeEl.style.top)
    }
  },

  drag(e) {
    if (!this.dragging) return

    const dx = (e.clientX - this.dragging.startX) / this.scale
    const dy = (e.clientY - this.dragging.startY) / this.scale

    this.dragging.element.style.left = `${this.dragging.originalX + dx}px`
    this.dragging.element.style.top = `${this.dragging.originalY + dy}px`

    // Update edges
    this.updateEdges()
  },

  endDrag() {
    if (!this.dragging) return

    const node = this.nodes.find(n => n.id === this.dragging.nodeId)
    if (node) {
      node.position.x = parseFloat(this.dragging.element.style.left)
      node.position.y = parseFloat(this.dragging.element.style.top)

      // Notify LiveView of position change
      this.pushEvent("nodes_change", {
        nodes: [{ id: node.id, position: node.position }]
      })
    }

    this.dragging = null
  },

  selectNode(id) {
    // Remove previous selection
    this.el.querySelectorAll('.flow-node.selected').forEach(el => {
      el.classList.remove('selected')
    })

    if (id) {
      const nodeEl = this.el.querySelector(`[data-id="${id}"]`)
      if (nodeEl) {
        nodeEl.classList.add('selected')
      }
      this.pushEvent("select_node", { id })
    } else {
      this.pushEvent("select_node", { id: null })
    }

    this.selectedNode = id
  },

  startConnection(handle, e) {
    // Store connection start info
    this.connectionStart = {
      nodeId: handle.closest('.flow-node').dataset.id,
      handleType: handle.dataset.handleType,
      handleId: handle.dataset.handleId
    }

    // Create temporary connection line
    const svg = this.el.querySelector('.flow-edges')
    this.tempLine = document.createElementNS('http://www.w3.org/2000/svg', 'line')
    this.tempLine.classList.add('flow-edge', 'temp')

    const rect = handle.getBoundingClientRect()
    const canvasRect = this.el.getBoundingClientRect()

    this.tempLine.setAttribute('x1', rect.left - canvasRect.left + rect.width / 2)
    this.tempLine.setAttribute('y1', rect.top - canvasRect.top + rect.height / 2)
    this.tempLine.setAttribute('x2', rect.left - canvasRect.left + rect.width / 2)
    this.tempLine.setAttribute('y2', rect.top - canvasRect.top + rect.height / 2)

    svg.appendChild(this.tempLine)

    // Track mouse for connection
    const moveHandler = (e) => {
      if (this.tempLine) {
        this.tempLine.setAttribute('x2', e.clientX - canvasRect.left)
        this.tempLine.setAttribute('y2', e.clientY - canvasRect.top)
      }
    }

    const upHandler = (e) => {
      document.removeEventListener('mousemove', moveHandler)
      document.removeEventListener('mouseup', upHandler)

      if (this.tempLine) {
        this.tempLine.remove()
        this.tempLine = null
      }

      // Check if dropped on another handle
      const targetHandle = document.elementFromPoint(e.clientX, e.clientY)?.closest('.flow-node-handle')
      if (targetHandle && targetHandle !== handle) {
        const targetNodeId = targetHandle.closest('.flow-node').dataset.id
        const targetHandleType = targetHandle.dataset.handleType

        // Only connect output to input
        if (this.connectionStart.handleType === 'output' && targetHandleType === 'input') {
          this.pushEvent("connect", {
            source: this.connectionStart.nodeId,
            target: targetNodeId,
            sourceHandle: this.connectionStart.handleId,
            targetHandle: targetHandle.dataset.handleId
          })
        }
      }

      this.connectionStart = null
    }

    document.addEventListener('mousemove', moveHandler)
    document.addEventListener('mouseup', upHandler)
  },

  updateEdges() {
    const svg = this.el.querySelector('.flow-edges')
    if (!svg) return

    svg.querySelectorAll('.flow-edge:not(.temp)').forEach((line, i) => {
      const edge = this.edges[i]
      if (!edge) return

      const sourceNode = this.el.querySelector(`[data-id="${edge.source}"]`)
      const targetNode = this.el.querySelector(`[data-id="${edge.target}"]`)

      if (sourceNode && targetNode) {
        const sourceRect = sourceNode.getBoundingClientRect()
        const targetRect = targetNode.getBoundingClientRect()
        const canvasRect = this.el.getBoundingClientRect()

        // Connect from right side of source to left side of target
        line.setAttribute('x1', sourceRect.right - canvasRect.left)
        line.setAttribute('y1', sourceRect.top - canvasRect.top + sourceRect.height / 2)
        line.setAttribute('x2', targetRect.left - canvasRect.left)
        line.setAttribute('y2', targetRect.top - canvasRect.top + targetRect.height / 2)
      }
    })
  },

  getCategoryStyles(color) {
    // Map Tailwind color names to styles for the canvas nodes
    const colorStyles = {
      emerald: { border: '#10b981', bg: '#ecfdf5', text: '#047857' },
      purple: { border: '#a855f7', bg: '#faf5ff', text: '#7e22ce' },
      amber: { border: '#f59e0b', bg: '#fffbeb', text: '#b45309' },
      blue: { border: '#3b82f6', bg: '#eff6ff', text: '#1d4ed8' },
      rose: { border: '#f43f5e', bg: '#fff1f2', text: '#be123c' },
      gray: { border: '#9ca3af', bg: '#f9fafb', text: '#4b5563' }
    }
    return colorStyles[color] || colorStyles.gray
  },

  render() {
    this.el.innerHTML = `
      <div class="flow-canvas-inner absolute inset-0 bg-[url('data:image/svg+xml;base64,PHN2ZyB3aWR0aD0iNDAiIGhlaWdodD0iNDAiIHhtbG5zPSJodHRwOi8vd3d3LnczLm9yZy8yMDAwL3N2ZyI+PGRlZnM+PHBhdHRlcm4gaWQ9ImdyaWQiIHdpZHRoPSI0MCIgaGVpZ2h0PSI0MCIgcGF0dGVyblVuaXRzPSJ1c2VyU3BhY2VPblVzZSI+PHBhdGggZD0iTSAwIDEwIEwgNDAgMTAgTSAxMCAwIEwgMTAgNDAgTSAwIDIwIEwgNDAgMjAgTSAyMCAwIEwgMjAgNDAgTSAwIDMwIEwgNDAgMzAgTSAzMCAwIEwgMzAgNDAiIGZpbGw9Im5vbmUiIHN0cm9rZT0iI2UyZThmMCIgc3Ryb2tlLXdpZHRoPSIxIi8+PHBhdGggZD0iTSA0MCAwIEwgMCA0MCIgZmlsbD0ibm9uZSIgc3Ryb2tlPSJub25lIi8+PC9wYXR0ZXJuPjwvZGVmcz48cmVjdCB3aWR0aD0iMTAwJSIgaGVpZ2h0PSIxMDAlIiBmaWxsPSJ1cmwoI2dyaWQpIi8+PC9zdmc+')]">
        <svg class="flow-edges absolute inset-0 w-full h-full pointer-events-none">
          ${this.edges.map(edge => `
            <line
              class="flow-edge stroke-gray-400"
              stroke-width="2"
              data-id="${edge.id}"
            />
          `).join('')}
        </svg>
        ${this.nodes.map(node => {
          const styles = this.getCategoryStyles(node.data?.category_color)
          return `
          <div
            class="flow-node absolute rounded-lg shadow-lg cursor-move min-w-[180px] max-w-[220px]"
            style="left: ${node.position.x}px; top: ${node.position.y}px; border: 2px solid ${styles.border}; background: ${styles.bg};"
            data-id="${node.id}"
          >
            <div class="px-3 py-2 border-b" style="border-color: ${styles.border}20;">
              <div class="font-medium text-sm" style="color: ${styles.text};">${node.data?.label || node.type}</div>
            </div>
            ${node.data?.description ? `
              <div class="px-3 py-2">
                <div class="text-xs text-gray-500 line-clamp-2">${node.data.description}</div>
              </div>
            ` : ''}
            ${(node.data?.inputs || []).length > 0 ? `
              <div class="absolute left-0 top-1/2 -translate-x-1/2 -translate-y-1/2 flex flex-col gap-1">
                ${(node.data?.inputs || []).map(input => `
                  <div
                    class="flow-node-handle w-3 h-3 rounded-full border-2 border-white cursor-crosshair shadow"
                    style="background: ${styles.border};"
                    data-handle-type="input"
                    data-handle-id="${input}"
                    title="${input}"
                  ></div>
                `).join('')}
              </div>
            ` : ''}
            ${(node.data?.outputs || []).length > 0 ? `
              <div class="absolute right-0 top-1/2 translate-x-1/2 -translate-y-1/2 flex flex-col gap-1">
                ${(node.data?.outputs || []).map(output => `
                  <div
                    class="flow-node-handle w-3 h-3 rounded-full border-2 border-white cursor-crosshair shadow"
                    style="background: ${styles.border};"
                    data-handle-type="output"
                    data-handle-id="${output}"
                    title="${output}"
                  ></div>
                `).join('')}
              </div>
            ` : ''}
          </div>
        `}).join('')}
      </div>
    `

    // Update edge positions after rendering nodes
    requestAnimationFrame(() => this.updateEdges())
  }
}

const DraggableNode = {
  mounted() {
    this.el.addEventListener('dragstart', (e) => {
      e.dataTransfer.setData('application/node-type', this.el.dataset.nodeType)
      e.dataTransfer.effectAllowed = 'copy'
    })
  }
}

export { FlowCanvas, DraggableNode }
